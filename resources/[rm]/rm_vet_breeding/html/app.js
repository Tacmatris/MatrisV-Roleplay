/*
  rm_vet_breeding :: app.js
  Ansichten: Untersuchung (Zustand, Leiden, Behandeln, Hengst legen, Rechnung, Deckschein) und Praxis
  (offene Rechnungen, Traechtigkeiten/Fohlen abholen, Praxis-Tierarzt, Stall-Patienten). Dazu der Fortschrittsbalken ohne Fokus.
  Alle Texte per textContent; jede Aktion prueft der Server erneut (Distanz, Faehigkeit, Item, Zustimmung, Sperre).
*/
(() => {
  'use strict';
  const U = window.RMUI;
  const { h, btn, money, badge, fmtDate, $ } = U;

  U.addReasons({
    no_animal: 'Kein Tier gefunden.', too_far: 'Zu weit entfernt.', rate_limited: 'Bitte kurz warten.', no_capability: 'Dazu bist du nicht befugt.',
    not_on_duty: 'Dafür musst du im Dienst sein.', amount_exceeds_limit: 'Über deinem Rahmen.', no_treatment: 'Dafür gibt es keine Behandlung.',
    no_ailment: 'Dieses Leiden hat das Tier nicht (mehr).', item_missing: 'Dir fehlt das Mittel.', treat_failed: 'Die Behandlung schlug fehl.',
    not_at_practice: 'Nur in einer Tierarztpraxis oder an einem Stall.', not_at_clinic: 'Nur in einer Tierarztpraxis.', not_here: 'Das Tier ist nicht hier.',
    not_a_stallion: 'Das ist kein Hengst.', not_a_mare: 'Das ist keine Stute.', too_young: 'Das Tier ist noch zu jung.', not_healthy: 'Das Tier ist nicht gesund.',
    already_pregnant: 'Die Stute ist bereits trächtig.', breed_mismatch: 'Die Rassen passen nicht zusammen.', mare_cooldown: 'Die Stute braucht noch Ruhe.',
    stallion_cooldown: 'Der Hengst hat erst kürzlich gedeckt.', self_approval: 'Für eigene Tiere darfst du das nicht beurkunden.',
    pair_too_far: 'Hengst und Stute stehen zu weit auseinander.', owner_offline: 'Der Besitzer ist nicht da.', declined: 'Abgelehnt.',
    owner_insufficient_funds: 'Der Besitzer der Stute kann nicht zahlen.', stud_payout_failed: 'Das Deckgeld konnte nicht ausgezahlt werden.',
    insufficient_funds: 'Nicht genug Geld.', invalid_input: 'Ungültige Eingabe.', target_too_far: 'Der Besitzer ist zu weit weg.',
    too_many_open_bills: 'Der Besitzer hat zu viele offene Rechnungen.', bill_not_found: 'Rechnung nicht gefunden oder schon bezahlt.',
    not_available: 'Der Praxis-Tierarzt ist nicht verfügbar.', vet_on_duty: 'Ein Tierarzt ist im Dienst – ruf ihn.', not_owner: 'Das ist nicht dein Tier.',
    already_claimed: 'Das Fohlen wurde schon abgeholt.', not_due: 'Das Fohlen ist noch nicht so weit.', create_failed: 'Das Fohlen konnte nicht eingetragen werden.',
    db_error: 'Datenbankfehler.', busy: 'Gerade beschäftigt.', moved: 'Abgebrochen: du hast dich bewegt.', animal_moved: 'Abgebrochen: das Tier ist weggelaufen.',
    cancelled: 'Abgebrochen.', dead: 'Abgebrochen.', left: 'Abgebrochen.', not_ready: 'Die Praxis öffnet gleich.', lock_timeout: 'Gerade beschäftigt – bitte gleich noch einmal.',
    jobs_unavailable: 'Der Job-Creator ist nicht erreichbar.', timeout: 'Keine Antwort.', limit_reached: 'Du hast schon zu viele Pferde.',
  });

  const SPECIES = { horse: 'Pferd', dog: 'Hund' };
  const GENDER = { stallion: 'Hengst', mare: 'Stute', gelding: 'Wallach', male: 'Rüde', female: 'Hündin' };
  const STAGE = { foal: 'Fohlen', yearling: 'Jährling', adult: 'ausgewachsen', puppy: 'Welpe' };
  const STATUS = { stabled: ['im Stall', ''], injured: ['verletzt', 'err'], out: ['unterwegs', 'ok'] };
  const STATS = [['health', 'Gesundheit'], ['stamina', 'Ausdauer'], ['speed', 'Tempo'], ['accel', 'Antritt']];
  const RECORD = { treat: 'Behandlung', npc_treat: 'Praxis', gelding: 'Gelegt', cover: 'Deckakt', covered: 'Gedeckt', foaling: 'Fohlen', bill: 'Rechnung' };

  const S = { view: null, data: null, tab: null, busy: false, breed: null };
  const app = $('app');
  const frame = $('frame');
  const content = $('content');
  const panel = (...kids) => h('section', { class: 'panel rm-parchment' }, ...kids);
  const side = (...kids) => h('section', { class: 'panel side rm-parchment' }, ...kids);
  const table = (heads, rows, empty) => rows.length === 0
    ? h('div', { class: 'rm-empty', text: empty || 'Keine Einträge.' })
    : h('table', { class: 'rm-table' }, h('thead', null, h('tr', null, heads.map((x) => h('th', { text: x })))), h('tbody', null, rows));
  const kv = (pairs) => h('div', { class: 'kv' }, pairs.filter(Boolean).map(([k, v]) => [h('span', { text: k }), h('span', null, v)]));
  const stb = (map, key) => { const s = map[key] || [String(key || '–'), '']; return badge(s[0], s[1]); };
  const dateOnly = (ts) => ts ? new Date(Number(ts) * 1000).toLocaleDateString('de-DE') : '–';
  const left = (ts) => { const s = Number(ts || 0) - Math.floor(Date.now() / 1000); return s > 0 ? U.fmtMin(s) : 'jetzt'; };
  const meter = (label, v, lowAt) => [
    h('span', { class: 'lbl', text: label }),
    h('div', { class: 'meter' + (lowAt !== undefined && v <= lowAt ? ' low' : '') }, h('div', { style: `width:${Math.max(0, Math.min(100, Number(v) || 0))}%` })),
    h('span', { class: 'val', text: String(Math.round(Number(v) || 0)) }),
  ];
  const statMeters = (stats) => h('div', { class: 'meters' }, STATS.map(([k, l]) => meter(l, U.obj(stats)[k])));
  const statAvg = (stats) => { const s = U.obj(stats); return Math.round(STATS.reduce((a, [k]) => a + (Number(s[k]) || 0), 0) / STATS.length); };
  const ailBadges = (list) => h('div', { class: 'ails' }, U.arr(list).length ? U.arr(list).map((a) => badge(a.label, 'err')) : [badge('gesund', 'ok')]);

  // ---------------------------------------------------------------------------
  // Oeffnen / Schliessen
  // ---------------------------------------------------------------------------
  function hide() {
    S.view = null;
    S.data = null;
    S.breed = null;
    U.closeModal(null);
    app.classList.add('rm-hidden');
  }
  function close() {
    if (!S.view) return;
    hide();
    U.post('vet:close', {});
  }
  $('btn-close').addEventListener('click', close);

  function setFrame(cls) { frame.className = 'frame rm-leather' + (cls ? ' ' + cls : ''); }
  function setHead(title, subs) {
    $('vt-title').textContent = title;
    $('vt-sub').replaceChildren(...(subs || []).filter(Boolean));
  }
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

  /** Aufruf, der die Praxis-Ansicht neu liefert */
  async function run(promise, okMsg) {
    if (S.busy) return { ok: false };
    S.busy = true;
    const r = await U.act(promise, okMsg);
    S.busy = false;
    if (r.ok && r.data && typeof r.data === 'object' && S.view === 'clinic') { S.data = r.data; render(); }
    return r;
  }
  /** Zeitgesteuerte Arbeit (und Zustimmungen): Fenster schliessen, Fokus frei, Fortschritt bleibt sichtbar */
  async function hideRun(timeout, okText, name, ...args) {
    if (S.busy) return { ok: false };
    hide();
    await U.post('vet:hide', {});
    const r = await U.callT(timeout, name, ...args);
    if (r && r.ok) { if (okText) U.toast(typeof okText === 'function' ? okText(r.data) : okText, 'success'); } else U.toast(U.reason(r && r.data), 'error');
    return r;
  }

  // ---------------------------------------------------------------------------
  // Untersuchung
  // ---------------------------------------------------------------------------
  function examHead(d) {
    setFrame('medium');
    setHead(d.name || 'Tier', [badge(SPECIES[d.species] || d.species), d.breedLabel ? badge(d.breedLabel) : null,
      d.gender ? badge(GENDER[d.gender] || d.gender) : null, d.stage ? badge(STAGE[d.stage] || d.stage) : null,
      d.downed ? badge('am Boden', 'err') : null, d.own ? badge('dein Tier', 'ok') : null]);
  }

  function ailmentRows(d) {
    const list = U.arr(d.ailments);
    if (!list.length) return [h('div', { class: 'rm-empty', text: 'Keine Leiden festgestellt.' })];
    return list.map((a) => {
      let right = null;
      if (d.isVet && a.treat) {
        right = h('div', { class: 'row-inline' },
          h('span', { class: 'meta', text: `${a.itemLabel || a.item} (${a.have}×)` }),
          btn(a.treat, () => hideRun(120000, `${a.label} behandelt.`, 'treat', d.netId, a.key), a.have > 0 ? '' : 'ghost',
            a.have > 0 ? {} : { disabled: true, title: 'Dir fehlt das Mittel.' }));
      } else if (a.treat) {
        right = h('span', { class: 'meta', text: `Behandlung: ${a.treat} (${a.itemLabel || a.item})` });
      } else {
        right = h('span', { class: 'meta', text: 'nur in der Praxis' });
      }
      return h('div', { class: 'ail' }, h('span', { class: 't', text: a.label }), right);
    });
  }

  function pregnancyNote(d) {
    const p = d.pregnancy;
    if (!p) return null;
    return h('div', { class: 'note', text: p.due
      ? `Trächtig von ${p.sireName}. Das Fohlen ist da – in einer Tierarztpraxis abholen.`
      : `Trächtig von ${p.sireName}. Fohlen erwartet am ${fmtDate(p.dueAt)} (in ${left(p.dueAt)}).` });
  }

  function renderExam() {
    const d = S.data;
    examHead(d);
    setTabs([]);
    if (S.breed) return renderBreed();
    const main = panel(
      h('h2', { text: 'Befund' }),
      h('div', { class: 'meters' }, meter('Bindung', d.bond), meter('Futter', d.hunger, 20), meter('Pflege', d.clean, 20)),
      d.species === 'horse' && d.stats ? [h('h3', { text: 'Anlagen' }), statMeters(d.stats)] : null,
      h('h3', { text: 'Leiden' }), ailmentRows(d),
      pregnancyNote(d),
      !d.isVet && U.arr(d.ailments).length
        ? h('div', { class: 'note', text: 'Behandeln kann nur ein Tierarzt. Ohne Tierarzt im Dienst hilft der Praxis-Tierarzt in jeder Tierarztpraxis (gegen Gebühr).' })
        : null,
    );
    if (!d.isVet) return fill(main);
    fill(main, vetSide(d));
  }

  function vetSide(d) {
    const recs = U.arr(d.records);
    const kids = [
      h('h2', { text: 'Akte' }),
      kv([['Besitzer', d.ownerName || '–'], ['Ort', d.atPractice ? 'Praxis' : 'unterwegs']]),
      recs.length ? h('ul', { class: 'records' }, recs.map((r) => h('li', { text: `${fmtDate(r.created_at)} · ${RECORD[r.kind] || r.kind}: ${r.note || ''} (${r.vet_name || 'Praxis'})` })))
        : h('div', { class: 'rm-empty', text: 'Noch keine Einträge.' }),
    ];
    if (d.canGeld) {
      kids.push(h('h3', { text: 'Hengst legen' }),
        h('div', { class: 'note warn', text: 'Endgültig. Der Besitzer muss zustimmen.' }),
        btn('Zum Wallach machen', async () => {
          if (!await U.confirm('Hengst legen', `${d.name} wird zum Wallach. Das lässt sich nicht rückgängig machen.`, 'Legen', true)) return;
          U.toast('Warte auf Zustimmung des Besitzers …', 'info');
          hideRun(120000, `${d.name} ist jetzt ein Wallach.`, 'geld', d.netId);
        }, 'danger'));
    }
    if (d.canBill) kids.push(billForm(d));
    if (d.canBreed && !d.pregnancy) {
      kids.push(h('h3', { text: 'Zucht' }), btn('Deckschein ausstellen …', () => loadBreed(d.netId)));
    }
    if (!d.atPractice && d.species === 'horse') {
      kids.push(h('div', { class: 'note', text: 'Hengst legen und Deckscheine nur in einer Praxis oder an einem Stall.' }));
    }
    return side(...kids);
  }

  function billForm(d) {
    const f = { amount: 1000, reason: `Behandlung ${d.name}` };
    return h('div', null,
      h('h3', { text: 'Rechnung an den Besitzer' }),
      U.field('Betrag', U.moneyInp(f.amount, (v) => { f.amount = v || 0; })),
      U.field('Grund', U.inp(f.reason, (v) => { f.reason = v; }, { maxlength: 160 })),
      btn('Rechnung stellen', async () => {
        if (S.busy) return;
        S.busy = true;
        U.toast('Der Besitzer wird gefragt …', 'info');
        const r = await U.callT(45000, 'bill', d.ownerSrc, f.amount, f.reason);
        S.busy = false;
        if (!r || !r.ok) return U.toast(U.reason(r && r.data), 'error');
        U.toast(r.data && r.data.paid ? `Rechnung Nr. ${r.data.id} bezahlt.` : `Rechnung Nr. ${r.data && r.data.id} ist offen.`, r.data && r.data.paid ? 'success' : 'info');
      }));
  }

  // ---------------------------------------------------------------------------
  // Deckschein
  // ---------------------------------------------------------------------------
  async function loadBreed(mareNet) {
    if (S.busy) return;
    S.busy = true;
    const r = await U.call('breedCandidates', mareNet);
    S.busy = false;
    if (!r || !r.ok) return U.toast(U.reason(r && r.data), 'error');
    S.breed = { info: r.data, sel: null, fee: 0 };
    render();
  }

  function renderBreed() {
    const b = S.breed;
    const info = U.obj(b.info);
    const mare = U.obj(info.mare);
    const list = U.arr(info.stallions);
    const chosen = list.find((x) => x.netId === b.sel);
    const rows = list.map((s) => h('div', {
      class: 'stallion' + (s.netId === b.sel ? ' sel' : '') + (s.ok ? '' : ' off'), tabindex: s.ok ? '0' : '-1', role: 'button',
      onclick: () => { if (!s.ok) return; b.sel = s.netId; if (s.sameOwner) b.fee = 0; render(); },
      onkeydown: (e) => { if (s.ok && (e.key === 'Enter' || e.key === ' ')) { e.preventDefault(); b.sel = s.netId; if (s.sameOwner) b.fee = 0; render(); } },
    },
    h('div', null, h('div', { class: 't', text: s.name }), h('div', { class: 'meta', text: `${s.breedLabel} · Anlagen Ø ${statAvg(s.stats)}${s.sameOwner ? ' · gleicher Besitzer' : ''}` })),
    s.ok ? badge(s.netId === b.sel ? 'gewählt' : 'geeignet', 'ok') : badge(U.reason(s.why), 'err')));

    const left_ = panel(
      h('h2', { text: `Stute: ${mare.name || '?'}` }),
      h('div', { class: 'meta', text: mare.breedLabel || '' }), statMeters(mare.stats),
      h('h3', { text: 'Hengste in der Nähe' }),
      list.length ? rows : h('div', { class: 'rm-empty', text: 'Kein Hengst in der Nähe. Der Hengst muss ausgegeben und neben der Stute stehen.' }));
    const right = side(
      h('h2', { text: 'Deckschein' }),
      chosen ? [
        kv([['Hengst', chosen.name], ['Rasse', chosen.breedLabel]]),
        h('h3', { text: 'Anlagen des Hengstes' }), statMeters(chosen.stats),
        chosen.sameOwner ? h('div', { class: 'note', text: 'Beide Tiere gehören demselben Besitzer – kein Deckgeld.' })
          : U.field('Deckgeld', U.moneyInp(b.fee, (v) => { b.fee = Math.max(0, Math.min(Number(info.maxStudFee) || 0, v)); renderBreedSum(); }, { max: (Number(info.maxStudFee) || 0) / 100 })),
      ] : h('div', { class: 'rm-empty', text: 'Wähle einen geeigneten Hengst.' }),
      h('div', { id: 'breed-sum', class: 'note' }),
      h('div', { class: 'note', text: 'Beide Besitzer müssen zustimmen. Der Besitzer der Stute zahlt Deckgeld und Praxisgebühr. Das Fohlen gehört später dem, dem die Stute bei der Geburt gehört.' }),
      h('div', { class: 'row-inline' },
        btn('Zurück', () => { S.breed = null; render(); }, 'ghost'),
        btn('Ausstellen', async () => {
          if (!chosen) return;
          const fee = chosen.sameOwner ? 0 : b.fee;
          if (!await U.confirm('Deckschein', `${mare.name} × ${chosen.name}: Deckgeld ${money(fee)} + Praxisgebühr ${money(info.certifyFee)}. Beide Besitzer werden gefragt.`, 'Ausstellen')) return;
          U.toast('Warte auf die Zustimmung der Besitzer …', 'info');
          hideRun(180000, 'Deckschein ausgestellt. Die Stute ist gedeckt.', 'certify', mare.netId, chosen.netId, fee);
        }, '', chosen ? {} : { disabled: true })));
    fill(left_, right);
    renderBreedSum();
  }
  function renderBreedSum() {
    const el = $('breed-sum');
    if (!el || !S.breed) return;
    const b = S.breed;
    const info = U.obj(b.info);
    const chosen = U.arr(info.stallions).find((x) => x.netId === b.sel);
    const fee = chosen && !chosen.sameOwner ? b.fee : 0;
    el.textContent = `Deckgeld ${money(fee)} + Praxisgebühr ${money(info.certifyFee)} = ${money(fee + (Number(info.certifyFee) || 0))} (zahlt der Besitzer der Stute)`;
  }

  // ---------------------------------------------------------------------------
  // Praxis
  // ---------------------------------------------------------------------------
  function clinicTabs(d) {
    const list = [{ id: 'bills', label: `Rechnungen (${U.arr(d.bills).length})` }, { id: 'foals', label: 'Trächtigkeit' }];
    if (d.npc) list.push({ id: 'npc', label: 'Praxis-Tierarzt' });
    if (d.patients) list.push({ id: 'patients', label: `Stall-Patienten (${U.arr(d.patients).length})` });
    return list;
  }
  function renderClinic() {
    const d = S.data;
    const p = U.obj(d.practice);
    setFrame('');
    setHead(p.label || 'Tierarztpraxis', [badge('Bargeld ' + money(d.cash))]);
    setTabs(clinicTabs(d));
    const views = { bills: viewBills, foals: viewFoals, npc: viewNpc, patients: viewPatients };
    fill((views[S.tab] || viewBills)());
  }

  function viewBills() {
    const rows = U.arr(S.data.bills).map((b) => h('tr', null,
      h('td', { text: `Nr. ${b.id}` }), h('td', { text: b.reason || '' }), h('td', { text: b.vet_name || '' }), h('td', { text: dateOnly(b.created_at) }),
      h('td', { text: money(b.amount) }),
      h('td', { class: 'td-right' }, btn('Bezahlen', async () => {
        if (!await U.confirm('Rechnung bezahlen', `Nr. ${b.id} über ${money(b.amount)} bezahlen?`, 'Bezahlen')) return;
        run(U.call('billPay', b.id), 'Rechnung bezahlt.');
      }))));
    return panel(h('h2', { text: 'Offene Tierarztrechnungen' }), table(['Nr.', 'Grund', 'Tierarzt', 'Datum', 'Betrag', ''], rows, 'Keine offenen Rechnungen.'));
  }

  function viewFoals() {
    const rows = U.arr(S.data.pregnancies).map((p) => h('tr', null,
      h('td', { text: p.damName }), h('td', { text: fmtDate(p.dueAt) }),
      h('td', null, p.due ? badge('Fohlen da', 'ok') : badge(`noch ${left(p.dueAt)}`)),
      h('td', { class: 'td-right' }, p.due ? btn('Fohlen abholen', () => run(U.call('claimFoal', p.id), 'Das Fohlen ist eingetragen und steht im Stall.')) : null)));
    return panel(h('h2', { text: 'Trächtige Stuten' }), table(['Stute', 'Erwartet', 'Stand', ''], rows, 'Keine deiner Stuten ist trächtig.'),
      h('div', { class: 'note', text: 'Das Fohlen bekommt Papiere auf deinen Namen und wächst im Stall heran, bevor es geritten werden kann.' }));
  }

  function viewNpc() {
    const n = U.obj(S.data.npc);
    const animals = U.arr(n.animals);
    const head = n.available
      ? h('div', { class: 'note', text: 'Der Praxis-Tierarzt versorgt alle Leiden gegen Gebühr pro Leiden. Das Tier muss hier sein: im Stall dieser Stadt oder neben der Praxis.' })
      : h('div', { class: 'note warn', text: `Es ${n.vets === 1 ? 'ist ein Tierarzt' : `sind ${n.vets} Tierärzte`} im Dienst – bitte einen Tierarzt rufen.` });
    const cards = animals.map((a) => h('div', { class: 'card' + (a.here ? ' here' : '') },
      h('div', { class: 'name', text: a.name }),
      h('span', { class: 'stamp' + (a.here ? ' ok' : ''), text: a.here ? 'hier' : 'nicht hier' }),
      h('div', { class: 'meta', text: `${SPECIES[a.species] || a.species} · ${a.label || ''}` }),
      ailBadges(a.ailments),
      h('div', { class: 'price', text: money(a.fee) }),
      h('div', { class: 'actions' }, btn('Versorgen lassen', async () => {
        if (!await U.confirm('Praxis-Tierarzt', `${a.name} versorgen lassen für ${money(a.fee)}?`, 'Bezahlen')) return;
        hideRun(120000, `${a.name} wurde versorgt.`, 'npcTreat', a.species, a.id);
      }, '', n.available && a.here ? {} : { disabled: true }))));
    return panel(h('h2', { text: 'Praxis-Tierarzt' }), head,
      cards.length ? h('div', { class: 'cards' }, cards) : h('div', { class: 'rm-empty', text: 'Keines deiner Tiere ist krank.' }));
  }

  function viewPatients() {
    const list = U.arr(S.data.patients);
    const cards = list.map((p) => h('div', { class: 'card' },
      h('div', { class: 'name', text: p.name }), stb(STATUS, p.status),
      h('div', { class: 'meta', text: `${p.breedLabel || ''} · Besitzer: ${p.ownerName || '–'}` }),
      U.arr(p.ailments).map((a) => h('div', { class: 'ail' }, h('span', { class: 't', text: a.label }),
        a.treat ? btn(`${a.treat} (${a.have}×)`, () => hideRun(120000, `${p.name}: ${a.label} behandelt.`, 'treatStabled', p.id, a.key),
          a.have > 0 ? '' : 'ghost', a.have > 0 ? {} : { disabled: true, title: `Dir fehlt: ${a.itemLabel || a.item}` }) : h('span', { class: 'meta', text: '–' })))));
    return panel(h('h2', { text: 'Pferde im Stall dieser Stadt' }),
      cards.length ? h('div', { class: 'cards' }, cards) : h('div', { class: 'rm-empty', text: 'Kein krankes Pferd im Stall.' }));
  }

  // ---------------------------------------------------------------------------
  // Steuerung
  // ---------------------------------------------------------------------------
  function render() {
    if (!S.view) return;
    if (S.view === 'exam') renderExam();
    else if (S.view === 'clinic') renderClinic();
  }
  function open(view, data) {
    U.closeModal(null);
    S.view = view;
    S.data = data || {};
    S.busy = false;
    S.breed = null;
    S.tab = view === 'clinic' ? (U.arr(S.data.bills).length ? 'bills' : U.arr(S.data.pregnancies).some((p) => p.due) ? 'foals' : S.data.patients ? 'patients' : S.data.npc ? 'npc' : 'bills') : null;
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
    $('pg-label').textContent = d.label || 'Behandlung';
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

  // ---------------------------------------------------------------------------
  // Tastatur & Nachrichten
  // ---------------------------------------------------------------------------
  U.installKeys({
    isOpen: () => S.view !== null,
    close: () => { if (S.breed) { S.breed = null; render(); } else close(); },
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
