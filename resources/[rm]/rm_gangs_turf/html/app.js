/*
  rm_gangs_turf :: app.js
  Ansichten 'turf' (Revierbuch: Reviere, Einfluss, Krieg, Schutzgeld) und 'offer' (Schutzvertrag anbieten). Fortschritt ohne Fokus.
  Alle Texte per textContent; der Server prueft alles erneut.
*/
(() => {
  'use strict';
  const U = window.RMUI;
  const { h, btn, money, badge, $ } = U;

  U.addReasons({
    invalid_zone: 'Unbekanntes Revier.', not_in_zone: 'Dafür musst du im Revier stehen.', already_owner: 'Das Revier gehört euch schon.',
    not_enough_influence: 'Zu wenig Einfluss in diesem Revier.', not_leading: 'Eine andere Bande hat hier mehr Einfluss.',
    war_required: 'Der Halter ist noch stark – das geht nur mit einem Revierkrieg.', war_running: 'Hier läuft bereits ein Revierkrieg.',
    zone_free: 'Das Revier ist frei – einfach beanspruchen.', gang_at_war: 'Eine der Banden führt schon einen Krieg.',
    zone_cooldown: 'Nach dem letzten Krieg herrscht hier vorerst Ruhe.', not_enough_rivals: 'Zu wenig Gesetzeshüter im Dienst für einen Bandenkrieg.',
    too_many_participants: 'Zu viele Bandenmitglieder im Dienst für die Zahl der Gesetzeshüter.', not_your_turf: 'Das ist nicht euer Revier.',
    target_too_far: 'Die Person ist zu weit entfernt.', not_business_boss: 'Die Person leitet dieses Geschäft nicht.', own_business: 'Nicht beim eigenen Geschäft.',
    too_many_contracts: 'Ihr habt schon zu viele Schutzverträge.', already_protected: 'Dieses Geschäft zahlt euch bereits.', declined: 'Abgelehnt.',
    business_broke: 'Die Geschäftskasse reicht nicht.', amount_exceeds_limit: 'Betrag über deinem Rahmen (Rang).', invalid_input: 'Ungültige Eingabe.',
    no_capability: 'Dazu bist du nicht befugt.', quota_exhausted: 'Euer Kontingent ist erschöpft.', not_found: 'Nicht gefunden.', self: 'Das geht nicht.',
  });

  const S = { view: null, data: null, busy: false, tab: 'zones', sel: null, offer: null };
  const app = $('app');
  const frame = $('frame');
  const content = $('content');
  const panel = (...kids) => h('section', { class: 'panel rm-parchment' }, ...kids);
  const side = (...kids) => h('section', { class: 'panel side rm-parchment' }, ...kids);
  const kv = (pairs) => h('div', { class: 'kv' }, pairs.filter(Boolean).map(([k, v]) => [h('span', { text: k }), h('span', null, v)]));
  const meter = (v, max, cls) => h('div', { class: 'meter' + (cls ? ' ' + cls : '') }, h('div', { style: `width:${Math.max(0, Math.min(100, (Number(v) || 0) * 100 / (Number(max) || 1)))}%` }));
  const clock = (ts) => ts > 0 ? new Date(ts * 1000).toLocaleTimeString('de-DE', { hour: '2-digit', minute: '2-digit' }) : '–';
  const dayStr = (ts) => ts > 0 ? new Date(ts * 1000).toLocaleDateString('de-DE', { day: '2-digit', month: '2-digit' }) : '–';

  function hide() {
    S.view = null;
    S.data = null;
    U.closeModal(null);
    app.classList.add('rm-hidden');
  }
  function close() {
    if (!S.view) return;
    hide();
    U.post('turf:close', {});
  }
  $('btn-close').addEventListener('click', close);
  function fill(...kids) { content.replaceChildren(...[].concat(...kids).filter(Boolean)); }

  async function run(promise, okMsg) {
    if (S.busy) return { ok: false };
    S.busy = true;
    const r = await U.act(promise, okMsg);
    S.busy = false;
    if (r.ok && r.data && typeof r.data === 'object' && S.view === 'turf') { S.data = r.data; render(); }
    return r;
  }

  // ---------------------------------------------------------------------------
  // Revierbuch
  // ---------------------------------------------------------------------------
  function tabs() {
    const d = S.data;
    const p = d.protection || {};
    const list = [['zones', 'Reviere']];
    if ((d.gang && d.can.protect) || U.arr(p.businesses).length) list.push(['protection', 'Schutzgeld']);
    if (!list.find(([k]) => k === S.tab)) S.tab = 'zones';
    $('tabs').replaceChildren(...list.map(([k, l]) => h('button', {
      class: 'rm-tab' + (S.tab === k ? ' active' : ''), role: 'tab', 'aria-selected': S.tab === k ? 'true' : 'false', type: 'button', text: l,
      onclick: () => { S.tab = k; render(); },
    })));
  }

  function zoneCard(z) {
    const d = S.data;
    const stamp = z.war ? ['Krieg', 'err'] : z.owner ? [z.mine ? 'Euer Revier' : 'besetzt', z.mine ? 'ok' : ''] : ['frei', 'ok'];
    const pick = () => { S.sel = z.id; render(); };
    return h('div', { class: 'card' + (S.sel === z.id ? ' sel' : ''), tabindex: '0', onclick: pick, onkeydown: (e) => { if (e.key === 'Enter') pick(); } },
      h('div', { class: 'name', text: z.label }), h('span', { class: 'stamp ' + stamp[1], text: stamp[0] }),
      h('div', { class: 'meta', text: `Halter: ${z.owner || 'niemand'}${z.here ? ' · du bist hier' : ''}` }),
      d.gang ? [h('div', { class: 'meta', text: `Euer Einfluss: ${z.myInfluence} / ${d.cfg.max}` }), meter(z.myInfluence, d.cfg.max, 'mine')] : null);
  }

  function warBox(w) {
    const t = S.data.now;
    const active = w.status === 'active';
    return h('div', { class: 'war' }, h('div', { class: 'case-head' }, h('strong', { text: 'Revierkrieg' }), badge(active ? 'läuft' : 'angekündigt', active ? 'err' : 'warn')),
      h('div', { text: `${w.attacker} greift ${w.defender} an` }),
      h('div', { class: 'score', text: `${(w.score && w.score.attacker) || 0} : ${(w.score && w.score.defender) || 0}` }),
      h('div', { class: 'small', text: active ? `Ende ${clock(w.endsAt)} (noch ${Math.max(0, Math.ceil((w.endsAt - t) / 60))} Min.)` : `Beginn ${clock(w.startsAt)}` }),
      w.side ? h('div', { class: 'note', text: 'Gewertet wird Anwesenheit: lebende Mitglieder im Dienst im Revier, alle 30 Sekunden. Bei Gleichstand hält der Verteidiger.' }) : null);
  }

  function renderZones() {
    const d = S.data;
    const zones = U.arr(d.zones);
    const sel = zones.find((z) => z.id === S.sel) || zones.find((z) => z.here) || null;
    const left = panel(h('h2', { text: d.gang ? `Reviere · ${d.gang.label}` : 'Reviere' }), h('div', { class: 'cards' }, zones.map(zoneCard)));
    if (!sel) return fill(left, side(h('div', { class: 'small', text: 'Revier auswählen.' }), d.isLaw && !d.gang ? h('div', { class: 'note', text: 'Ansicht des Gesetzes: Halter und angekündigte Kriege.' }) : null));
    const right = [h('h2', { text: sel.label }), kv([['Halter', sel.owner || 'niemand'], ['Stadt', sel.city], ['Läden', String(sel.stores)],
      sel.cooldownUntil > d.now ? ['Waffenruhe bis', `${dayStr(sel.cooldownUntil)} ${clock(sel.cooldownUntil)}`] : null])];
    if (sel.war) right.push(warBox(sel.war));
    if (d.gang && U.arr(sel.influence).length) {
      right.push(h('h3', { text: 'Einfluss' }), ...U.arr(sel.influence).map((x) => h('div', null,
        h('div', { class: 'inf-row' }, h('span', { text: `${x.label}${x.owner ? ' (Halter)' : ''}` }), h('span', { class: 'td-right', text: String(x.points) })),
        meter(x.points, d.cfg.max, x.mine ? 'mine' : ''))));
    }
    if (d.gang) {
      const acts = [];
      if (d.can.claim && !sel.mine && !sel.war) {
        acts.push(btn('Beanspruchen', () => run(U.call('claim', sel.id), 'Revier beansprucht.'), '', sel.here ? {} : { disabled: true, title: 'Im Revier stehen' }));
      }
      if (d.can.war && sel.owner && !sel.mine && !sel.war) {
        acts.push(btn('Revierkrieg ansagen', async () => {
          if (await U.confirm('Revierkrieg', `Krieg um ${sel.label} gegen ${sel.owner}: ${d.cfg.prep} Min. Vorlauf, ${d.cfg.duration} Min. Kampf. Beide Banden und das Gesetz werden benachrichtigt.`, 'Ansagen', true)) {
            run(U.call('declareWar', sel.id), 'Krieg angesagt.');
          }
        }, 'danger', sel.here ? {} : { disabled: true, title: 'Im Revier stehen' }));
      }
      if (acts.length) right.push(h('div', { class: 'rm-row' }, ...acts));
      right.push(h('div', { class: 'small', text: `Einfluss wächst, wenn Mitglieder im Dienst im Revier sind; Gesetzeshüter drücken ihn. Beanspruchen ab ${d.cfg.claimMin}, Krieg ab ${d.cfg.warMin}.` }));
    }
    fill(left, side(...right));
  }

  function contractCard(c, cancel) {
    return h('div', { class: 'card' }, h('div', { class: 'name', text: cancel ? c.gang : c.business }),
      c.missed > 0 ? h('span', { class: 'stamp err', text: `${c.missed}× offen` }) : h('span', { class: 'stamp ok', text: 'zahlt' }),
      h('div', { class: 'meta', text: `${c.zoneLabel} · ${money(c.amount)} je Periode · fällig ${dayStr(c.dueAt)}` }),
      h('div', { class: 'meta', text: `bisher ${money(c.paid)}` }),
      h('div', { class: 'rm-row actions' }, btn(cancel ? 'Kündigen' : 'Beenden', async () => {
        const text = cancel ? 'Wer nicht zahlt, bekommt den Druck der Bande zu spüren.' : 'Der Vertrag endet sofort.';
        if (await U.confirm('Schutzvertrag beenden', text, 'Beenden', true)) run(U.call('cancelProtection', c.id), 'Vertrag beendet.');
      }, 'ghost')));
  }

  function renderProtection() {
    const d = S.data;
    const p = d.protection || {};
    const gang = U.arr(p.gang);
    const biz = U.arr(p.business);
    const parts = [];
    if (d.gang && d.can.protect) {
      parts.push(h('h2', { text: 'Unsere Schutzverträge' }), gang.length ? h('div', { class: 'cards' }, gang.map((c) => contractCard(c, false))) : h('div', { class: 'rm-empty', text: 'Noch kein Geschäft zahlt.' }));
    }
    if (U.arr(p.businesses).length) {
      parts.push(h('h2', { text: 'Mein Geschäft zahlt an' }), biz.length ? h('div', { class: 'cards' }, biz.map((c) => contractCard(c, true))) : h('div', { class: 'rm-empty', text: 'Keine Verträge.' }));
    }
    fill(panel(...parts), side(h('div', { class: 'note', text: 'Schutzgeld geht von der Geschäftskasse an die Bandenkasse (Job-Creator), einmal je Periode. Zwei ausgefallene Zahlungen beenden den Vertrag.' }),
      d.gang && d.can.protect ? h('div', { class: 'small', text: 'Neuen Vertrag anbieten: vor der Geschäftsleitung im eigenen Revier /schutzgeld. Vor einem Laden: Erpressung (Schwarzgeld, 1× täglich).' }) : null));
  }

  // ---------------------------------------------------------------------------
  // Angebot
  // ---------------------------------------------------------------------------
  function renderOffer() {
    const d = S.data;
    const o = S.offer || (S.offer = { business: (U.arr(d.businesses)[0] || {}).key || '', amount: d.min });
    frame.className = 'frame small rm-leather';
    $('tf-title').textContent = 'Schutz anbieten';
    $('tf-sub').replaceChildren(badge(d.zone || ''));
    $('tabs').replaceChildren();
    fill(panel(h('div', { class: 'form' },
      kv([['Gegenüber', d.name || '?'], ['Periode', `${d.days} Tage`]]),
      U.field('Geschäft', U.sel(U.arr(d.businesses).map((b) => ({ value: b.key, label: b.label })), o.business, (v) => { o.business = v; })),
      U.field(`Betrag je Periode (${money(d.min)}–${money(d.max)})`, U.moneyInp(o.amount, (v) => { o.amount = v; })),
      h('div', { class: 'note', text: 'Die Geschäftsleitung muss zustimmen; die erste Zahlung geht sofort.' }),
      h('div', { class: 'rm-row' }, btn('Anbieten', async () => {
        if (!o.amount || o.amount < d.min || o.amount > d.max) return U.toast(U.reason('invalid_input'), 'error');
        if (S.busy) return;
        S.busy = true;
        const r = await U.act(U.callT(30000, 'offer', { target: d.target, business: o.business, amount: o.amount }), 'Vertrag geschlossen.');
        S.busy = false;
        if (r.ok) close();
      }), btn('Abbrechen', close, 'ghost')))));
  }

  function render() {
    if (S.view === 'offer') return renderOffer();
    if (S.view !== 'turf') return;
    const d = S.data;
    frame.className = 'frame rm-leather';
    $('tf-title').textContent = 'Revierbuch';
    $('tf-sub').replaceChildren(d.gang ? badge(d.gang.label, 'ok') : badge(d.isLaw ? 'Gesetz' : 'Gast'));
    tabs();
    if (S.tab === 'protection') renderProtection();
    else renderZones();
  }
  function open(view, data) {
    U.closeModal(null);
    S.view = view;
    S.data = data || {};
    S.busy = false;
    S.sel = null;
    S.tab = 'zones';
    S.offer = null;
    app.classList.remove('rm-hidden');
    render();
    setTimeout(() => content.focus(), 0);
  }

  // ---------------------------------------------------------------------------
  // Fortschritt ohne Fokus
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

  U.installKeys({ isOpen: () => S.view !== null, close });
  U.onMessage({
    open: (m) => open(m.view, m.data),
    close: () => hide(),
    progress: (m) => progressShow(m.data || {}),
    progressEnd: () => progressHide(),
  });
})();
