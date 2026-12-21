/*
  rm_companions :: app.js
  Ansicht 'kennel': Meine Hunde (Ausfuehren, Zurueckbringen, Umbenennen, Papiere, Erholung, Verkauf), Kaufen, Spuerhund (K9).
  Dazu der Fortschrittsbalken ohne Fokus. Alle Texte per textContent; der Server prueft jede Aktion erneut.
*/
(() => {
  'use strict';
  const U = window.RMUI;
  const { h, btn, money, badge, $ } = U;

  U.addReasons({
    not_at_kennel: 'Nur an einem Hundezwinger.', not_owner: 'Das ist nicht dein Hund.', not_in_kennel: 'Der Hund ist nicht im Zwinger.',
    wrong_kennel: 'Der Hund ist in einem anderen Zwinger.', dog_injured: 'Der Hund ist verletzt.', dog_out: 'Du hast schon einen Hund dabei.',
    spawn_pending: 'Einen Moment …', not_out: 'Du hast keinen Hund dabei.', dog_downed: 'Dein Hund ist bewusstlos.', dog_too_far: 'Der Hund muss mit zum Zwinger.',
    dog_limit: 'Du hast schon so viele Hunde, wie erlaubt.', invalid_name: 'Ungültiger Name (2–20 Zeichen, Buchstaben/Ziffern).', invalid_input: 'Ungültige Eingabe.',
    insufficient_funds: 'Nicht genug Geld.', rename_cooldown: 'Umbenennen geht nur einmal am Tag.', too_new: 'Erst nach einem Tag im Besitz.',
    daily_cap: 'Der Zwinger kauft heute nichts mehr an.', dog_changed: 'Der Hund hat sich geändert – bitte neu laden.', payout_failed: 'Auszahlung fehlgeschlagen.',
    target_too_far: 'Der Käufer muss neben dir stehen.', sale_cooldown: 'Weiterverkauf erst später.', buyer_dog_limit: 'Der Käufer hat schon genug Hunde.',
    declined: 'Abgelehnt.', buyer_insufficient_funds: 'Der Käufer kann nicht zahlen.', not_injured: 'Der Hund ist nicht verletzt.',
    not_ready_yet: 'Die Erholung dauert noch.', db_error: 'Datenbankfehler.', rate_limited: 'Bitte kurz warten.', timeout: 'Keine Antwort.',
    not_ready: 'Der Zwinger öffnet gleich.', no_capability: 'Dazu bist du nicht befugt.', not_at_station: 'Nur an einer Sheriff-Station oder einem Zwinger.',
    k9_already_out: 'Dein Spürhund ist schon draußen.', pool_exhausted: 'Kein Spürhund frei.', no_k9: 'Du hast keinen Spürhund dabei.',
    issue_failed: 'Papiere konnten nicht ausgestellt werden.', lock_timeout: 'Gerade beschäftigt – bitte gleich noch einmal.',
  });

  const STATUS = { kennel: ['im Zwinger', ''], out: ['dabei', 'ok'], injured: ['verletzt', 'err'] };
  const STAGE = { puppy: 'Welpe', adult: 'ausgewachsen' };
  const CMD = { follow: 'Fuß', sit: 'Sitz', stay: 'Bleib', guard: 'Wache' };

  const S = { view: null, data: null, tab: null, busy: false };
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
  const stb = (map, key) => { const s = map[key] || [String(key || '–'), '']; return h('span', { class: 'stamp' + (s[1] ? ' ' + s[1] : ''), text: s[0] }); };

  function hide() {
    S.view = null;
    S.data = null;
    U.closeModal(null);
    app.classList.add('rm-hidden');
  }
  function close() {
    if (!S.view) return;
    hide();
    U.post('cmp:close', {});
  }
  $('btn-close').addEventListener('click', close);

  let currentTabs = [];
  function setTabs(list) {
    currentTabs = list;
    if (list.length && !list.some((x) => x.id === S.tab)) S.tab = list[0].id;
    $('tabs').replaceChildren(...list.map((x, i) => h('button', {
      class: 'rm-tab' + (x.id === S.tab ? ' active' : ''), role: 'tab', type: 'button', text: `${i + 1} ${x.label}`,
      'aria-selected': x.id === S.tab ? 'true' : 'false', onclick: () => { S.tab = x.id; render(); },
    })));
    $('hint').textContent = list.length ? `1–${list.length} = Reiter · ESC / Rücktaste = Schließen` : 'ESC / Rücktaste = Schließen';
  }
  function fill(...kids) { content.replaceChildren(...[].concat(...kids).filter(Boolean)); }

  async function run(promise, okMsg) {
    if (S.busy) return { ok: false };
    S.busy = true;
    const r = await U.act(promise, okMsg);
    S.busy = false;
    if (r.ok && r.data && typeof r.data === 'object' && !r.data.pending && S.view) { S.data = r.data; render(); }
    return r;
  }
  /** Aktion, nach der das Fenster zugeht (Ausfuehren, K9) */
  async function closeRun(name, ...args) {
    if (S.busy) return;
    S.busy = true;
    const r = await U.call(name, ...args);
    S.busy = false;
    if (!r || !r.ok) return U.toast(U.reason(r && r.data), 'error');
    close();
  }

  // ---------------------------------------------------------------------------
  // Meine Hunde
  // ---------------------------------------------------------------------------
  function sellDialog(x) {
    const f = { target: '', price: Math.max(100, x.value) };
    const body = h('div', null,
      h('p', { text: `${x.name} an einen Spieler neben dir verkaufen. Der Käufer muss zustimmen und zahlt zuerst.` }),
      U.field('Spieler-ID', U.num('', (v) => { f.target = v; }, { min: 1, step: 1 })),
      U.field('Preis', U.moneyInp(f.price, (v) => { f.price = v || 0; }, { max: (Number(U.obj(S.data.info).p2pMax) || 100000) / 100 })));
    U.modal('Hund verkaufen', body, [
      { label: 'Abbrechen', value: false, cls: 'rm-btn ghost' },
      { label: 'Angebot machen', value: true, cls: 'rm-btn', primary: true },
    ]).then(async (ok) => {
      if (!ok) return;
      if (S.busy) return;
      S.busy = true;
      U.toast('Der Käufer wird gefragt …', 'info');
      const r = await U.callT(45000, 'sellPlayer', x.id, Number(f.target), f.price);
      S.busy = false;
      if (!r || !r.ok) return U.toast(U.reason(r && r.data), 'error');
      U.toast(`${x.name} verkauft.`, 'success');
      if (S.view) { S.data = r.data; render(); }
    });
  }

  function dogCard(x) {
    const info = U.obj(S.data.info);
    const actions = [];
    const knocked = U.arr(x.ailments).includes('knocked_out');
    if (x.status === 'kennel' && x.here && !knocked) actions.push(btn('Ausführen', () => closeRun('retrieve', x.id)));
    if (x.status === 'out') actions.push(btn('Zurückbringen', () => run(U.call('store'), `${x.name} ist im Zwinger.`)));
    if (x.status === 'injured') {
      actions.push(btn(x.recoverReady ? `Erholung ${money(info.recoveryFee)}` : `Erholt ab ${U.fmtDate(x.recoverAt)}`,
        () => run(U.call('recover', x.id), `${x.name} ist wieder auf den Beinen.`), '', x.recoverReady && x.here ? {} : { disabled: true }));
    }
    actions.push(btn('Umbenennen', async () => {
      const n = await U.prompt('Umbenennen', `Neuer Name (${info.nameMin}–${info.nameMax} Zeichen)`, x.name, { maxlength: info.nameMax || 20 });
      if (n === null) return;
      run(U.call('rename', x.id, String(n).trim()), 'Umbenannt.');
    }, 'ghost'));
    actions.push(btn(`Papiere ${money(info.papersFee)}`, () => run(U.call('papers', x.id), 'Neue Papiere liegen in deiner Tasche.'), 'ghost'));
    if (x.status === 'kennel' && x.here) {
      actions.push(btn(`An Zwinger ${money(x.buyback)}`, async () => {
        if (!await U.confirm('An den Zwinger verkaufen', `${x.name} für ${money(x.buyback)} abgeben? Das lässt sich nicht rückgängig machen.`, 'Verkaufen', true)) return;
        run(U.call('sellNpc', x.id));
      }, 'ghost', x.tooNew || x.buyback > (Number(info.buybackLeft) || 0) ? { disabled: true, title: x.tooNew ? 'Erst nach einem Tag im Besitz' : 'Tageslimit' } : {}));
      actions.push(btn('An Spieler …', () => sellDialog(x), 'ghost'));
    }
    const unlocked = Object.keys(CMD).filter((k) => U.obj(x.unlocked)[k]).map((k) => CMD[k]).join(', ');
    return h('div', { class: 'card' + (x.here ? ' here' : '') },
      h('div', { class: 'name', text: x.name }), stb(STATUS, x.status),
      h('div', { class: 'meta', text: `${x.breedLabel} · ${x.genderLabel} · ${STAGE[x.stage] || x.stage} · Marke Nr. ${x.id}${x.here ? '' : ' · ' + x.kennelLabel}` }),
      h('div', { class: 'meters' }, meter('Bindung', x.bond), meter('Gehorsam', x.obedience), meter('Futter', x.hunger, 20), meter('Pflege', x.clean, 20)),
      h('div', { class: 'ails' }, U.arr(x.ailmentLabels).length ? U.arr(x.ailmentLabels).map((a) => badge(a.label, 'err')) : [badge('gesund', 'ok')],
        x.papers ? badge('Papiere', 'ok') : badge('ohne Papiere', 'warn')),
      h('div', { class: 'meta', text: `Befehle: ${unlocked || '–'} · Wert ${money(x.value)}` }),
      h('div', { class: 'actions row-inline' }, actions));
  }

  function viewDogs() {
    const d = S.data;
    const info = U.obj(d.info);
    const dogs = U.arr(d.dogs);
    return [
      panel(h('h2', { text: `Meine Hunde (${dogs.length}/${info.maxDogs})` }),
        dogs.length ? h('div', { class: 'cards' }, dogs.map(dogCard)) : h('div', { class: 'rm-empty', text: 'Du hast noch keinen Hund.' })),
      side(h('h2', { text: 'Pflege & Befehle' }),
        h('div', { class: 'note', text: 'Futter, Leckerli und Bürste benutzt du aus dem Inventar neben deinem Hund. Gehorsam wächst durch Ausbildung (Leckerli) und schaltet Befehle frei.' }),
        kv(Object.keys(CMD).map((k) => [CMD[k], `ab Gehorsam ${U.obj(info.unlock)[k] || 0}`])),
        h('div', { class: 'note', text: 'Befehle: /fuss, /sitz, /bleib, /wache, /hund (rufen), /hundweg (heimschicken) – oder am Hund über die Zielauswahl.' }),
        h('div', { class: 'note', text: `Der Zwinger kauft heute noch für ${money(info.buybackLeft)} an.` })),
    ];
  }

  // ---------------------------------------------------------------------------
  // Kaufen
  // ---------------------------------------------------------------------------
  function viewBuy() {
    const d = S.data;
    const info = U.obj(d.info);
    const f = { gender: 'male', name: '' };
    const cards = U.arr(d.catalog).map((b) => h('div', { class: 'card' },
      h('div', { class: 'name', text: b.label }),
      h('div', { class: 'meta', text: `Lernt ${b.learn >= 1.1 ? 'schnell' : b.learn <= 0.9 ? 'langsam' : 'normal'}` }),
      h('div', { class: 'price', text: money(b.price) }),
      h('div', { class: 'actions' }, btn('Kaufen …', async () => {
        f.name = '';
        f.gender = 'male';
        const body = h('div', null,
          U.field('Name', U.inp('', (v) => { f.name = v; }, { maxlength: info.nameMax || 20 })),
          U.field('Geschlecht', U.sel([{ value: 'male', label: 'Rüde' }, { value: 'female', label: 'Hündin' }], f.gender, (v) => { f.gender = v; })),
          h('p', { class: 'meta', text: `${b.label} für ${money(b.price)} zzgl. Handelsabgabe der Stadt.` }));
        const ok = await U.modal('Hund kaufen', body, [
          { label: 'Abbrechen', value: false, cls: 'rm-btn ghost' }, { label: 'Kaufen', value: true, cls: 'rm-btn', primary: true }]);
        if (!ok) return;
        run(U.call('buy', b.key, f.gender, String(f.name).trim()), 'Gekauft.');
      }, '', U.arr(d.dogs).length >= info.maxDogs ? { disabled: true, title: 'Hunde-Limit erreicht' } : {}))));
    return panel(h('h2', { text: 'Hunde zu verkaufen' }), h('div', { class: 'cards' }, cards));
  }

  // ---------------------------------------------------------------------------
  // Spuerhund
  // ---------------------------------------------------------------------------
  function viewK9() {
    const k = U.obj(S.data.k9);
    const rows = U.arr(k.entries).map((e) => h('div', { class: 'card' },
      h('div', { class: 'name', text: e.label }),
      h('div', { class: 'meta', text: `${e.job} · ${e.out}/${e.maxOut} im Einsatz` }),
      h('div', { class: 'actions' }, btn('Mitnehmen', () => closeRun('k9Out', e.job, e.model), '', k.mine || e.out >= e.maxOut ? { disabled: true } : {}))));
    return [panel(h('h2', { text: 'Spürhunde' }), h('div', { class: 'cards' }, rows)),
      side(h('h2', { text: 'Einsatz' }),
        h('div', { class: 'note', text: 'Der Spürhund nimmt mit /faehrte die jüngste Spur an seinem Standort auf (mindestens 30 Sekunden alt, höchstens 10 Minuten). Jede Aufnahme wird protokolliert.' }),
        k.mine ? btn('Spürhund zurückgeben', async () => {
          const r = await U.call('k9Return');
          if (!r || !r.ok) return U.toast(U.reason(r && r.data), 'error');
          U.toast('Spürhund zurückgegeben.', 'success');
          const o = await U.call('open');
          if (o && o.ok && S.view) { S.data = o.data; render(); }
        }, 'ghost') : null)];
  }

  // ---------------------------------------------------------------------------
  // Steuerung
  // ---------------------------------------------------------------------------
  function render() {
    if (S.view !== 'kennel') return;
    const d = S.data;
    frame.className = 'frame rm-leather';
    $('cp-title').textContent = U.obj(d.kennel).label || 'Hundezwinger';
    $('cp-sub').replaceChildren(badge('Bargeld ' + money(d.cash)));
    const tabs = [{ id: 'dogs', label: 'Meine Hunde' }, { id: 'buy', label: 'Kaufen' }];
    if (d.k9) tabs.push({ id: 'k9', label: 'Spürhund' });
    setTabs(tabs);
    const views = { dogs: viewDogs, buy: viewBuy, k9: viewK9 };
    fill((views[S.tab] || viewDogs)());
  }
  function open(view, data) {
    U.closeModal(null);
    S.view = view;
    S.data = data || {};
    S.busy = false;
    S.tab = U.arr(S.data.dogs).length ? 'dogs' : 'buy';
    app.classList.remove('rm-hidden');
    render();
    setTimeout(() => content.focus(), 0);
  }

  let pgTimer = null;
  function progressShow(d) {
    const total = Math.max(1, Number(d.seconds) || 1) * 1000;
    const start = Date.now();
    $('pg-label').textContent = d.label || 'Ausbildung';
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

  U.installKeys({
    isOpen: () => S.view !== null,
    close,
    onKey: (e, typing) => {
      if (typing || !currentTabs.length || !/^[1-9]$/.test(e.key)) return;
      const t = currentTabs[Number(e.key) - 1];
      if (t) { e.preventDefault(); S.tab = t.id; render(); }
    },
  });

  U.onMessage({
    open: (m) => open(m.view, m.data),
    close: () => hide(),
    progress: (m) => progressShow(m.data || {}),
    progressEnd: () => progressHide(),
  });
})();
