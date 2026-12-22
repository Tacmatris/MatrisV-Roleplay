/*
  rm_smuggler_tunnels :: app.js
  Ansichten 'book' (Tunnelbuch), 'entrance' (Handlungen am Eingang), 'dealer' (Haendler/Abnehmer). Fortschritt ohne Fokus.
  Koordinaten erscheinen hier nie. Alle Texte per textContent; der Server prueft alles erneut.
*/
(() => {
  'use strict';
  const U = window.RMUI;
  const { h, btn, badge, $ } = U;

  U.addReasons({
    invalid_tunnel: 'Unbekannter Tunnel.', no_capability: 'Dazu bist du nicht befugt.', cooldown: 'Bitte später erneut.', cannot_carry: 'Du kannst das nicht mehr tragen.',
    invalid_amount: 'Ungültige Menge.', no_dealer: 'Hier handelt niemand.', run_open: 'Ihr habt schon eine Ladung unterwegs.', not_enough_dirty: 'Nicht genug Schwarzgeld.',
    not_enough_rivals: 'Zu wenig Zöllner im Dienst – heute läuft nichts.', too_many_participants: 'Zu viele Leute für diese Fahrt.', no_run: 'Ihr habt keine Ladung von uns.',
    too_fast: 'So schnell kann niemand hier sein. Komm später wieder.', run_expired: 'Die Ware ist zu lange unterwegs gewesen – kein Geschäft.', no_crates: 'Du hast keine Kisten dabei.',
  });

  const S = { view: null, data: null, busy: false, n: 1 };
  const app = $('app');
  const frame = $('frame');
  const content = $('content');
  const panel = (...kids) => h('section', { class: 'panel rm-parchment' }, ...kids);
  const side = (...kids) => h('section', { class: 'panel side rm-parchment' }, ...kids);
  const kv = (pairs) => h('div', { class: 'kv' }, pairs.filter(Boolean).map(([k, v]) => [h('span', { text: k }), h('span', null, v)]));
  const meter = (v) => h('div', { class: 'meter' }, h('div', { style: `width:${Math.max(0, Math.min(100, Number(v) || 0))}%` }));
  const ROLE = { owner: 'eure Bande', key: 'mit Schlüssel', builder: 'Erbauer', law: 'Gesetz' };
  const stampCls = (s) => (s === 'hidden' ? 'ok' : s === 'discovered' ? '' : 'err');

  function hide() {
    S.view = null;
    S.data = null;
    U.closeModal(null);
    app.classList.add('rm-hidden');
  }
  function close() {
    if (!S.view) return;
    hide();
    U.post('tn:close', {});
  }
  $('btn-close').addEventListener('click', close);
  function fill(...kids) { content.replaceChildren(...[].concat(...kids).filter(Boolean)); }

  async function act(promise, okMsg) {
    if (S.busy) return { ok: false };
    S.busy = true;
    const r = await U.act(promise, okMsg);
    S.busy = false;
    return r;
  }
  // Handlungen mit Dauer: der Client schliesst die Ansicht und startet sie (Fortschritt ohne Fokus)
  const long = (action) => { S.view = null; app.classList.add('rm-hidden'); U.post('tn:act', { action }); };

  // ---------------------------------------------------------------------------
  // Tunnelbuch
  // ---------------------------------------------------------------------------
  function renderBook() {
    const d = S.data;
    const list = U.arr(d.tunnels);
    frame.className = 'frame rm-leather';
    $('tn-title').textContent = 'Tunnelbuch';
    $('tn-sub').replaceChildren(badge(d.isLaw ? 'Gesetz' : 'Schmuggel'));
    $('tabs').replaceChildren();
    fill(panel(h('h2', { text: d.isLaw ? 'Bekannte Tunnel' : 'Unsere Wege' }), list.length ? h('div', { class: 'cards' }, list.map((t) => h('div', { class: 'card' },
      h('div', { class: 'name', text: t.label }), h('span', { class: 'stamp ' + stampCls(t.status), text: t.statusLabel }),
      h('div', { class: 'meta', text: `${t.region} · ${ROLE[t.role] || ''}${t.role === 'law' || t.role === 'builder' ? ` · ${t.owner || 'herrenlos'}` : ''}` }),
      t.role !== 'law' ? [h('div', { class: 'meta', text: `Zustand ${t.condition} %` }), meter(t.condition)] : null,
      t.canKeys ? h('div', { class: 'rm-row actions' },
        btn('Schlüssel ausgeben', () => act(U.call('issueKey', t.id), 'Schlüssel ausgegeben.'), 'ghost'),
        btn('Schlösser tauschen', async () => {
          if (await U.confirm('Schlösser tauschen', 'Alle bisher ausgegebenen Schlüssel werden wertlos.', 'Tauschen', true)) act(U.call('revokeKeys', t.id), 'Alle alten Schlüssel sind ungültig.');
        }, 'ghost')) : null)))
      : h('div', { class: 'rm-empty', text: d.isLaw ? 'Noch kein Tunnel entdeckt. Mit /tunnelsuche das Gelände absuchen.' : 'Keine Tunnel bekannt.' })),
    side(d.isLaw
      ? h('div', { class: 'note', text: 'Entdeckte Eingänge sind auf der Karte markiert. Versiegeln am Eingang: Alle Schlüssel werden ungültig, die Bande braucht Zeit und Material zum Wiederherstellen.' })
      : [h('div', { class: 'note', text: 'Wer durch den Tunnel geht, hinterlässt Spuren: Je öfter er benutzt wird, desto eher findet ihn das Gesetz.' }),
        h('h3', { text: 'Material zum Abstützen' }), h('ul', { class: 'mats' }, U.arr(d.materials).map((m) => h('li', { text: `${m.count}× ${m.label || m.item}` })))]));
  }

  // ---------------------------------------------------------------------------
  // Eingang
  // ---------------------------------------------------------------------------
  function renderEntrance() {
    const d = S.data;
    const a = d.actions || {};
    frame.className = 'frame small rm-leather';
    $('tn-title').textContent = d.label;
    $('tn-sub').replaceChildren(badge(d.statusLabel, stampCls(d.status) || 'warn'));
    $('tabs').replaceChildren();
    const acts = [];
    if (a.travel) acts.push(btn('Hindurchgehen', () => long('travel')));
    if (a.repair) acts.push(btn(d.owner ? 'Instand setzen' : 'Freilegen & übernehmen', () => long('repair'), 'ghost'));
    if (a.seal) acts.push(btn('Versiegeln', () => long('seal'), 'danger'));
    fill(panel(kv([['Gegend', d.region], d.role !== 'law' ? ['Zustand', `${d.condition} %`] : null, ['Halter', d.owner || 'herrenlos'], ['Zugang', ROLE[d.role] || '–']]),
      d.role !== 'law' ? meter(d.condition) : null,
      a.repair ? [h('h3', { text: 'Benötigtes Material' }), h('ul', { class: 'mats' }, U.arr(d.materials).map((m) => h('li', { text: `${m.count}× ${m.label || m.item}` })))] : null,
      acts.length ? h('div', { class: 'rm-row' }, ...acts) : h('div', { class: 'note', text: 'Hier kannst du gerade nichts tun.' }),
      a.travel ? h('div', { class: 'small', text: 'Pferde passen nicht hindurch. Jeder Durchgang nutzt den Tunnel ab.' }) : null));
  }

  // ---------------------------------------------------------------------------
  // Haendler / Abnehmer
  // ---------------------------------------------------------------------------
  function renderDealer() {
    const d = S.data;
    frame.className = 'frame small rm-leather';
    $('tn-title').textContent = (d.supplier || d.buyer || {}).label || 'Handel';
    $('tn-sub').replaceChildren(badge(d.supplier ? 'Händler' : 'Abnehmer'));
    $('tabs').replaceChildren();
    const parts = [kv([['Schwarzgeld', `$${d.dirty}`], ['Kisten dabei', String(d.crates)],
      d.run ? ['Ladung', `${d.run.crates} Kiste(n), seit ${Math.max(0, Math.round((d.now - d.run.startedAt) / 60))} Min.${d.run.usedTunnel ? ' · durch den Tunnel' : ''}`] : null])];
    if (d.supplier) {
      if (d.run) parts.push(h('div', { class: 'note', text: 'Bring erst die letzte Ladung an den Mann.' }));
      else {
        parts.push(U.field(`Kisten (1–${d.maxCrates}) zu je $${d.supplier.price}`, U.num(S.n, (v) => { S.n = v; }, { min: '1', max: String(d.maxCrates), step: '1' })),
          btn('Kaufen', async () => {
            const n = Math.round(Number(S.n) || 0);
            if (n < 1 || n > d.maxCrates) return U.toast(U.reason('invalid_amount'), 'error');
            const r = await act(U.call('buy', n), null);
            if (r.ok) { U.toast(`${r.data.crates} Kiste(n) geladen. Mindestens ${d.minMinutes} Minuten unterwegs, höchstens ${d.expireMinutes}.`, 'success'); close(); }
          }));
      }
    }
    if (d.buyer) {
      parts.push(h('div', { class: 'small', text: `Zahlt $${d.buyer.payout} je Kiste aus eurer Ladung.` }),
        btn('Verkaufen', async () => {
          const r = await act(U.call('sell'), null);
          if (r.ok) { U.toast(`${r.data.crates} Kiste(n) verkauft: $${r.data.dollars} Schwarzgeld.`, 'success'); close(); }
        }, '', d.run ? {} : { disabled: true, title: 'Keine Ladung' }));
    }
    parts.push(h('div', { class: 'note warn', text: 'Wer über die Straße fährt statt durch einen Tunnel, wird leichter verraten.' }));
    fill(panel(...parts));
  }

  function render() {
    if (S.view === 'book') renderBook();
    else if (S.view === 'entrance') renderEntrance();
    else if (S.view === 'dealer') renderDealer();
  }
  function open(view, data) {
    U.closeModal(null);
    S.view = view;
    S.data = data || {};
    S.busy = false;
    S.n = 1;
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
