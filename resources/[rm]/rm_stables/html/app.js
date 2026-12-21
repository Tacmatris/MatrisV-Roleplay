/*
  rm_stables :: app.js
  Ansichten: Stall (Meine Pferde, Meine Wagen, Pferdekauf, Stall-Bestand, Wagenkauf, Betrieb, Dienst-Fuhrpark) und Brandzeichen.
  Alle Texte per textContent; jede Aktion prueft der Server erneut.
*/
(() => {
  'use strict';
  const U = window.RMUI;
  const { h, btn, money, badge, fmtDate, $ } = U;

  U.addReasons({
    not_at_stable: 'Nur am Stall.', not_owner: 'Das ist nicht dein Tier.', not_stabled: 'Es steht gerade nicht im Stall.', wrong_stable: 'Es steht in einem anderen Stall.',
    horse_limit: 'Du hast schon die Höchstzahl an Pferden.', wagon_limit: 'Du hast schon die Höchstzahl an Wagen.', buyer_horse_limit: 'Der Käufer hat keinen Platz mehr.',
    invalid_name: 'Ungültiger Name (2–24 Zeichen, Buchstaben).', invalid_input: 'Ungültige Eingabe.', insufficient_funds: 'Nicht genug Geld.',
    buyer_insufficient_funds: 'Der Käufer kann nicht zahlen.', declined: 'Abgelehnt.', target_too_far: 'Die Person ist nicht mehr am Stall.',
    sale_cooldown: 'Das Tier wurde gerade erst gehandelt.', too_new: 'Erst nach einem Tag Besitz an den Stall verkaufbar.', pregnant: 'Die Stute ist trächtig.',
    saddlebag_not_empty: 'Erst die Satteltaschen leeren.', wagon_not_empty: 'Erst die Ladefläche leeren.', daily_cap: 'Der Stall kauft heute nichts mehr von dir.',
    no_value: 'Dafür zahlt niemand etwas.', horse_changed: 'Das Pferd hat sich geändert – bitte neu laden.', wagon_changed: 'Der Wagen hat sich geändert.',
    payout_failed: 'Auszahlung fehlgeschlagen.', price_out_of_band: 'Preis außerhalb des erlaubten Bands.', stock_full: 'Der Stall-Bestand ist voll.',
    not_for_sale: 'Nicht (mehr) zu verkaufen.', price_changed: 'Der Preis hat sich geändert – bitte neu laden.', self_approval: 'Nicht beim eigenen Betrieb/an dich selbst.',
    no_capability: 'Dazu bist du nicht befugt (Job/Dienst).', insufficient_job_funds: 'Die Stall-Kasse reicht nicht.', amount_exceeds_limit: 'Über deinem Rahmen.',
    rename_cooldown: 'Erst morgen wieder umbenennen.', already_here: 'Steht schon hier.', not_injured: 'Nicht verletzt.', already_recovering: 'Wird schon gepflegt.',
    not_recovering: 'Keine Genesung beauftragt.', horse_out: 'Du hast schon ein Pferd draußen.', wagon_out: 'Du hast schon einen Wagen draußen.',
    spawn_pending: 'Wird gerade gebracht …', too_young: 'Noch zu jung zum Reiten.', horse_injured: 'Das Pferd ist verletzt.', horse_down: 'Das Pferd ist niedergestreckt.',
    horse_not_here: 'Dein Pferd muss hier am Stall stehen.', wagon_not_here: 'Dein Wagen muss hier am Stall stehen.', not_out: 'Es ist nicht unterwegs.',
    no_wagons_here: 'Dieser Stall führt keine Wagen.', pool_exhausted: 'Alle Dienst-Tiere/-Wagen sind unterwegs.', pool_already_out: 'Du hast schon eins aus dem Fuhrpark.',
    pool_not_here: 'Nichts davon steht am Stall.', no_license: 'Dafür brauchst du den Kutschen- & Führerschein.', license_not_carried: 'Du trägst deinen Schein nicht bei dir.',
    cannot_carry: 'Kein Platz im Inventar.', db_error: 'Datenbankfehler.', rate_limited: 'Bitte kurz warten.', not_ready: 'Der Stall öffnet gleich.',
    jobs_unavailable: 'Der Job-Creator ist nicht erreichbar.', timeout: 'Keine Antwort.', lock_timeout: 'Gerade beschäftigt – gleich nochmal.',
  });

  const STATUS = { stabled: ['im Stall', 'ok'], out: ['unterwegs', 'warn'], injured: ['verletzt', 'err'], transfer: ['wird umgestellt', ''], sold: ['verkauft', ''] };
  const STAGE = { foal: 'Fohlen', yearling: 'Jährling', adult: 'ausgewachsen' };
  const STATS = [['health', 'Gesundheit'], ['stamina', 'Ausdauer'], ['speed', 'Tempo'], ['accel', 'Antritt']];
  const TIER = { basic: 'Arbeitspferd', mid: 'Reitpferd', draft: 'Zugpferd', premium: 'Edelpferd' };

  const S = { view: null, data: null, tab: null, busy: false, offer: null };
  const app = $('app');
  const frame = $('frame');
  const content = $('content');
  const panel = (...kids) => h('section', { class: 'panel rm-parchment' }, ...kids);
  const kv = (pairs) => h('div', { class: 'kv' }, pairs.filter(Boolean).map(([k, v]) => [h('span', { text: k }), h('span', null, v)]));
  const stb = (key) => { const s = STATUS[key] || [String(key || '–'), '']; return badge(s[0], s[1]); };
  const left = (ts) => { const s = Number(ts || 0) - Math.floor(Date.now() / 1000); return s > 0 ? U.fmtMin(s) : 'jetzt'; };
  const meter = (label, v, lowAt) => [
    h('span', { class: 'lbl', text: label }),
    h('div', { class: 'meter' + (lowAt !== undefined && v <= lowAt ? ' low' : '') }, h('div', { style: `width:${Math.max(0, Math.min(100, Number(v) || 0))}%` })),
    h('span', { class: 'val', text: String(Math.round(Number(v) || 0)) }),
  ];
  const statMeters = (stats) => h('div', { class: 'meters' }, STATS.map(([k, l]) => meter(l, U.obj(stats)[k])));

  // ---------------------------------------------------------------------------
  // Oeffnen / Schliessen
  // ---------------------------------------------------------------------------
  function hide() {
    S.view = null;
    S.data = null;
    S.offer = null;
    U.closeModal(null);
    app.classList.add('rm-hidden');
  }
  function close() {
    if (!S.view) return;
    hide();
    U.post('stb:close', {});
  }
  $('btn-close').addEventListener('click', close);

  function setFrame(cls) { frame.className = 'frame rm-leather' + (cls ? ' ' + cls : ''); }
  function setHead(title, subs) {
    $('st-title').textContent = title;
    $('st-sub').replaceChildren(...(subs || []).filter(Boolean));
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

  /** Aufruf, der die Uebersicht neu liefert */
  async function run(promise, okMsg) {
    if (S.busy) return { ok: false };
    S.busy = true;
    const r = await U.act(promise, okMsg);
    S.busy = false;
    if (r.ok && r.data && typeof r.data === 'object' && S.view && r.data.stable) { S.data = r.data; render(); }
    return r;
  }
  /** Ausgabe: Fenster schliessen (Fokus frei), Tier/Wagen wird gebracht */
  async function hideRun(name, ...args) {
    if (S.busy) return;
    S.busy = true;
    const r = await U.call(name, ...args);
    S.busy = false;
    if (r && r.ok) { hide(); U.post('stb:hide', {}); } else U.toast(U.reason(r && r.data), 'error');
  }

  // ---------------------------------------------------------------------------
  // Stall
  // ---------------------------------------------------------------------------
  function stableTabs() {
    const d = S.data;
    const list = [{ id: 'horses', label: 'Meine Pferde' }];
    if (U.arr(d.wagons).length || U.obj(d.stable).wagons) list.push({ id: 'wagons', label: 'Meine Wagen' });
    list.push({ id: 'buy', label: 'Pferdekauf' });
    if (U.arr(d.stock).length) list.push({ id: 'stock', label: 'Stall-Bestand' });
    if (U.arr(d.wagonShop).length) list.push({ id: 'wagonShop', label: 'Wagenkauf' });
    if (d.job) list.push({ id: 'job', label: 'Betrieb' });
    if (d.pool) list.push({ id: 'pool', label: 'Dienst-Fuhrpark' });
    return list;
  }
  function renderStable() {
    const d = S.data;
    const s = U.obj(d.stable);
    setFrame('');
    setHead(s.label || 'Stall', [badge(s.cityLabel || ''), badge('Bargeld ' + money(d.cash)),
      badge(`Pferde ${U.arr(d.horses).length}/${U.obj(d.limits).horses || 0}`), badge(`Wagen ${U.arr(d.wagons).length}/${U.obj(d.limits).wagons || 0}`)]);
    setTabs(stableTabs());
    const views = { horses: viewHorses, wagons: viewWagons, buy: viewBuy, stock: viewStock, wagonShop: viewWagonShop, job: viewJob, pool: viewPool };
    fill((views[S.tab] || viewHorses)());
  }

  // ---- Meine Pferde ----------------------------------------------------------
  function horseActions(x) {
    const d = S.data;
    const acts = [];
    if (x.status === 'stabled' && x.here) {
      acts.push(btn('Ausreiten', () => hideRun('retrieve', x.id), null, x.ridable ? null : { disabled: true, title: 'Noch zu jung zum Reiten' }));
    }
    if (x.status === 'out' && !x.downed) {
      acts.push(btn('Einstellen', () => run(U.call('store', x.id), `${x.name} eingestellt.`)));
      acts.push(btn('Zurückschicken', () => run(U.call('dismiss', x.id), `${x.name} wird zurückgebracht.`), 'ghost'));
    }
    if (x.status === 'stabled' && !x.here && x.transferFee !== undefined) {
      acts.push(btn(`Hierher umstellen (${money(x.transferFee)})`, async () => {
        if (await U.confirm('Umstellen', `${x.name} wird aus dem ${x.stableLabel} hierher gebracht (ca. ${U.obj(d.fees).transferMinutes} Min.). Kosten ${money(x.transferFee)}.`, 'Umstellen')) {
          run(U.call('transfer', x.id), 'Wird umgestellt.');
        }
      }, 'ghost'));
    }
    if (x.status === 'injured' && x.here && x.recoverFee !== undefined) {
      acts.push(btn(`Genesung beauftragen (${money(x.recoverFee)})`, async () => {
        if (await U.confirm('Genesung', `Der Stall pflegt ${x.name} etwa ${U.obj(d.fees).recoveryHours} Std. lang gesund. Kosten ${money(x.recoverFee)}.`, 'Beauftragen')) {
          run(U.call('recover', x.id), 'Genesung beauftragt.');
        }
      }));
    }
    if (x.status !== 'sold') {
      acts.push(btn('Umbenennen', async () => {
        const n = await U.prompt('Umbenennen', 'Neuer Name', x.name, { maxlength: 24 });
        if (n) run(U.call('rename', x.id, n), 'Umbenannt.');
      }, 'ghost'));
      acts.push(btn(`Papiere (${money(U.obj(d.fees).papers)})`, async () => {
        if (await U.confirm('Pferdepapiere', 'Neue Papiere ausstellen? Die alten werden ungültig.', 'Ausstellen')) run(U.call('papers', x.id), 'Papiere ausgestellt.');
      }, 'ghost'));
      acts.push(btn(x.stolen ? 'Diebstahl-Meldung aufheben' : 'Als gestohlen melden', () => run(U.call('reportStolen', x.id, !x.stolen), 'Gespeichert.'), 'ghost'));
    }
    if (x.status === 'stabled' && x.here) acts.push(btn('Verkaufen …', () => sellDialog(x), 'ghost'));
    return acts;
  }

  function horseCard(x, opts) {
    opts = opts || {};
    const tags = [];
    if (x.stolen) tags.push(badge('als gestohlen gemeldet', 'err'));
    if (x.downed) tags.push(badge('niedergestreckt', 'err'));
    if (x.origin === 'bred') tags.push(badge(`Zucht · ${x.generation}. Generation`, ''));
    if (x.origin === 'wild') tags.push(badge('Wildfang', ''));
    const card = h('div', { class: 'card' + (x.here ? ' here' : '') },
      h('div', { class: 'name', text: x.name }),
      h('span', { class: 'stamp' + (x.status === 'injured' ? ' err' : x.status === 'stabled' && x.here ? ' ok' : ''), text: `Nr. ${x.id}` }),
      h('div', { class: 'meta', text: `${x.breedLabel}${x.coat ? ', ' + x.coat : ''} · ${x.genderLabel} · ${STAGE[x.stage] || x.stage} (${x.ageDays} Tage)` }),
      h('div', { class: 'row-inline' }, stb(x.status), badge(x.stableLabel || ''), ...tags),
      x.transferAt && x.status === 'transfer' ? h('div', { class: 'small', text: `Ankunft in ${left(x.transferAt)}` }) : null,
      x.recoverAt && x.status === 'injured' ? h('div', { class: 'small', text: `Wieder gesund in ${left(x.recoverAt)}` }) : null,
      statMeters(x.stats),
      opts.care === false ? null : h('div', { class: 'meters' }, meter('Bindung', x.bond), meter('Futter', x.hunger, 20), meter('Pflege', x.clean, 20)),
      U.arr(x.ailments).length ? h('div', { class: 'ails' }, U.arr(x.ailments).map((a) => badge(a.label, 'err'))) : null,
      opts.price !== undefined ? h('div', { class: 'price', text: money(opts.price) }) : h('div', { class: 'small', text: `Schätzwert ${money(x.value)}` }),
      opts.actions ? h('div', { class: 'actions' }, opts.actions) : null);
    return card;
  }

  function viewHorses() {
    const d = S.data;
    const list = U.arr(d.horses);
    if (!list.length) return panel(h('h2', { text: 'Meine Pferde' }), h('div', { class: 'rm-empty', text: 'Du besitzt noch kein Pferd. Im Reiter „Pferdekauf“ findest du welche.' }));
    return panel(h('h2', { text: 'Meine Pferde' }),
      h('div', { class: 'cards' }, list.map((x) => horseCard(x, { actions: horseActions(x) }))),
      h('div', { class: 'note', text: 'Pfeifen (H) oder /pferd ruft dein Pferd. /pferdweg schickt es zurück in seinen Stall. Futter und Bürste aus dem Inventar wirken nur in der Nähe des Pferdes.' }));
  }

  async function sellDialog(x) {
    const d = S.data;
    const near = U.arr(d.nearby);
    let mode = 'npc';
    let target = near.length ? near[0].id : null;
    let price = x.value;
    const body = h('div', { class: 'form' },
      U.field('Verkaufen an', U.sel([{ value: 'npc', label: `Den Stall (${money(x.buyback)})` }].concat(near.length ? [{ value: 'player', label: 'Eine Person hier' }] : []), mode, (v) => { mode = v; })),
      near.length ? U.field('Person', U.sel(near.map((p) => ({ value: p.id, label: p.name })), target, (v) => { target = Number(v); })) : null,
      near.length ? U.field('Preis (nur an Personen)', U.moneyInp(price, (v) => { price = v; })) : null,
      h('div', { class: 'small', text: 'Der Stall zahlt höchstens die Hälfte des Werts (Zuchttiere weniger) und nur bis zu einer Tagesgrenze. Beim Verkauf an Personen fällt die Handelsabgabe der Stadt an; die Satteltaschen gehen mit.' }));
    const r = await U.modal(`${x.name} verkaufen`, body, [{ label: 'Abbrechen', value: false, cls: 'rm-btn ghost' }, { label: 'Verkaufen', value: true, cls: 'rm-btn', primary: true }]);
    if (!r) return;
    if (mode === 'npc') run(U.call('sellNpc', x.id), 'Verkauft.');
    else if (target && price > 0) {
      U.toast('Angebot gesendet – warte auf Zustimmung …', 'info');
      run(U.callT(45000, 'sellPlayer', x.id, target, price), 'Verkauft.');
    }
  }

  // ---- Meine Wagen -----------------------------------------------------------
  function viewWagons() {
    const d = S.data;
    const list = U.arr(d.wagons);
    const s = U.obj(d.stable);
    const cards = list.map((w) => {
      const acts = [];
      if (w.status === 'stabled' && w.here && s.wagons) acts.push(btn('Anspannen', () => hideRun('wagonRetrieve', w.id)));
      if (w.status === 'out') acts.push(btn('Einstellen', () => run(U.call('wagonStore', w.id), 'Eingestellt.')));
      if (w.status === 'stabled' && !w.here && w.transferFee !== undefined && s.wagons) {
        acts.push(btn(`Hierher umstellen (${money(w.transferFee)})`, () => run(U.call('wagonTransfer', w.id), 'Wird umgestellt.'), 'ghost'));
      }
      if (w.status === 'stabled' && w.here) {
        acts.push(btn(`An den Stall verkaufen (${money(w.buyback)})`, async () => {
          if (await U.confirm('Wagen verkaufen', `${w.name} für ${money(w.buyback)} an den Stall verkaufen? Die Ladefläche muss leer sein.`, 'Verkaufen', true)) {
            run(U.call('sellWagonNpc', w.id), 'Verkauft.');
          }
        }, 'ghost'));
      }
      return h('div', { class: 'card' + (w.here ? ' here' : '') },
        h('div', { class: 'name', text: w.name }), h('span', { class: 'stamp', text: `Nr. ${w.id}` }),
        h('div', { class: 'meta', text: w.label }),
        h('div', { class: 'row-inline' }, stb(w.status), badge(w.stableLabel || ''), w.license ? badge('Kutschenschein nötig', 'warn') : null),
        w.status === 'transfer' ? h('div', { class: 'small', text: `Ankunft in ${left(w.transferAt)}` }) : null,
        h('div', { class: 'actions' }, acts));
    });
    return panel(h('h2', { text: 'Meine Wagen' }),
      cards.length ? h('div', { class: 'cards' }, cards) : h('div', { class: 'rm-empty', text: 'Du besitzt keinen Wagen.' }),
      s.wagons ? null : h('div', { class: 'note warn', text: 'Dieser Stall stellt keine Wagen bereit.' }));
  }

  // ---- Pferdekauf ------------------------------------------------------------
  function viewBuy() {
    const d = S.data;
    const list = U.arr(d.catalog);
    const cards = list.map((c) => h('div', { class: 'card' },
      h('div', { class: 'name', text: c.breedLabel }), h('span', { class: 'stamp', text: TIER[c.tier] || c.tier }),
      h('div', { class: 'meta', text: c.coat }),
      statMeters(c.stats),
      h('div', { class: 'price', text: money(c.price) }), h('div', { class: 'small', text: `zzgl. Abgabe ${money(c.tax)}` }),
      h('div', { class: 'actions' }, btn('Kaufen …', () => buyDialog(c)))));
    return panel(h('h2', { text: 'Pferdekauf' }),
      cards.length ? h('div', { class: 'cards' }, cards) : h('div', { class: 'rm-empty', text: 'Dieser Stall verkauft gerade keine Pferde.' }));
  }
  async function buyDialog(c) {
    let name = '';
    let gender = 'mare';
    const body = h('div', { class: 'form' },
      U.field('Name', U.inp('', (v) => { name = v; }, { maxlength: 24 })),
      U.field('Geschlecht', U.sel([{ value: 'mare', label: 'Stute' }, { value: 'stallion', label: 'Hengst' }], gender, (v) => { gender = v; })),
      h('div', { class: 'small', text: `${c.breedLabel}, ${c.coat}: ${money(c.price)} + Abgabe ${money(c.tax)} = ${money(c.price + c.tax)}. Die Pferdepapiere kommen in deine Tasche.` }));
    const r = await U.modal('Pferd kaufen', body, [{ label: 'Abbrechen', value: false, cls: 'rm-btn ghost' }, { label: 'Kaufen', value: true, cls: 'rm-btn', primary: true }]);
    if (r) run(U.call('buyHorse', c.idx, gender, name.trim()), 'Gekauft.');
  }

  // ---- Stall-Bestand ---------------------------------------------------------
  function viewStock() {
    const d = S.data;
    const cards = U.arr(d.stock).map((x) => horseCard(x, { care: false, price: x.price,
      actions: [btn('Kaufen', async () => {
        if (await U.confirm('Pferd kaufen', `${x.name} für ${money(x.price)} + Abgabe ${money(x.tax)} kaufen?`, 'Kaufen')) run(U.call('buyStock', x.id, x.price), 'Gekauft.');
      })] }));
    return panel(h('h2', { text: 'Stall-Bestand' }), h('div', { class: 'cards' }, cards),
      h('div', { class: 'note', text: 'Pferde aus dem Bestand des Stalls – angekauft, gefangen oder gezüchtet. Der Erlös geht in die Stall-Kasse.' }));
  }

  // ---- Wagenkauf -------------------------------------------------------------
  function viewWagonShop() {
    const d = S.data;
    const cards = U.arr(d.wagonShop).map((w) => h('div', { class: 'card' },
      h('div', { class: 'name', text: w.label }),
      w.license ? h('div', { class: 'row-inline' }, badge('Kutschenschein zum Fahren', 'warn')) : null,
      h('div', { class: 'price', text: money(w.price) }), h('div', { class: 'small', text: `zzgl. Abgabe ${money(w.tax)}` }),
      h('div', { class: 'actions' }, btn('Kaufen …', async () => {
        const n = await U.prompt('Wagen kaufen', `Name für ${w.label}`, '', { maxlength: 24 });
        if (n) run(U.call('buyWagon', w.idx, n.trim()), 'Gekauft.');
      }))));
    return panel(h('h2', { text: 'Wagenkauf' }), h('div', { class: 'cards' }, cards));
  }

  // ---- Betrieb ---------------------------------------------------------------
  function viewJob() {
    const d = S.data;
    const j = U.obj(d.job);
    const kids = [h('h2', { text: 'Betrieb' }),
      kv([['Stall-Kasse', money(j.funds)], ['Dienst', j.onDuty ? 'im Dienst' : 'außer Dienst'], ['Bestand', `${U.arr(j.stock).length} / ${j.stockMax}`]])];
    // Bestand bepreisen
    kids.push(h('h3', { text: 'Bestand an diesem Stall' }));
    const stock = U.arr(j.stock);
    if (!stock.length) kids.push(h('div', { class: 'rm-empty', text: 'Kein Bestand an diesem Stall.' }));
    else {
      kids.push(h('div', { class: 'cards' }, stock.map((x) => horseCard(x, { care: false,
        actions: j.manage ? [
          btn(x.salePrice > 0 ? `Preis ${money(x.salePrice)} ändern` : 'Zum Verkauf stellen', async () => {
            let p = x.salePrice || x.value;
            const body = h('div', { class: 'form' }, U.field(`Preis (${money(x.bandMin)} – ${money(x.bandMax)}, 0 = zurückziehen)`, U.moneyInp(p, (v) => { p = v; })));
            const r = await U.modal('Verkaufspreis', body, [{ label: 'Abbrechen', value: false, cls: 'rm-btn ghost' }, { label: 'Speichern', value: true, cls: 'rm-btn', primary: true }]);
            if (r && p !== null) run(U.call('stockPrice', x.id, p), 'Gespeichert.');
          }),
          btn('Umbenennen', async () => {
            const n = await U.prompt('Umbenennen', 'Name', x.name, { maxlength: 24 });
            if (n) run(U.call('stockRename', x.id, n.trim()), 'Umbenannt.');
          }, 'ghost'),
        ] : null }))));
    }
    // Ankauf
    if (j.trade) {
      kids.push(h('h3', { text: 'Ankauf aus der Stall-Kasse' }));
      const near = U.arr(d.nearby);
      if (!near.length) kids.push(h('div', { class: 'small', text: 'Niemand in der Nähe. Der Verkäufer muss mit seinem Pferd hier am Stall stehen.' }));
      else {
        let target = near[0].id;
        kids.push(h('div', { class: 'row-inline' },
          U.sel(near.map((p) => ({ value: p.id, label: p.name })), target, (v) => { target = Number(v); }),
          btn('Pferde ansehen', async () => {
            const r = await U.call('jobOffers', target);
            if (!r.ok) return U.toast(U.reason(r.data), 'error');
            S.offer = r.data;
            render();
          })));
      }
      const o = S.offer;
      if (o) {
        kids.push(h('div', { class: 'small', text: `Pferde von ${o.name} an diesem Stall:` }));
        const hs = U.arr(o.horses);
        if (!hs.length) kids.push(h('div', { class: 'rm-empty', text: 'Keine verkäuflichen Pferde hier.' }));
        kids.push(h('div', { class: 'cards' }, hs.map((x) => horseCard(x, { care: false,
          actions: [btn(x.tooNew ? 'Gerade erst gehandelt' : `Ankaufen (max. ${money(x.maxPrice)})`, async () => {
            let p = x.maxPrice;
            const body = h('div', { class: 'form' }, U.field(`Angebot (höchstens ${money(x.maxPrice)})`, U.moneyInp(p, (v) => { p = v; })),
              h('div', { class: 'small', text: 'Der Verkäufer muss zustimmen. Die Satteltaschen müssen leer sein.' }));
            const r = await U.modal('Pferd ankaufen', body, [{ label: 'Abbrechen', value: false, cls: 'rm-btn ghost' }, { label: 'Angebot senden', value: true, cls: 'rm-btn', primary: true }]);
            if (r && p > 0) {
              U.toast('Angebot gesendet – warte auf Zustimmung …', 'info');
              const res = await run(U.callT(45000, 'jobBuy', o.target, x.id, p), 'Angekauft.');
              if (res.ok) S.offer = null;
            }
          }, null, x.tooNew ? { disabled: true } : null)] }))));
      }
    }
    // Genesung
    if (j.care) {
      kids.push(h('h3', { text: 'Pferde in Genesung' }));
      const rec = U.arr(j.recovering);
      kids.push(rec.length ? h('table', { class: 'rm-table' }, h('thead', null, h('tr', null, ['Pferd', 'Rasse', 'Gesund in', ''].map((x) => h('th', { text: x })))),
        h('tbody', null, rec.map((x) => h('tr', null, h('td', { text: `${x.name} (Nr. ${x.id})` }), h('td', { text: x.breedLabel }), h('td', { text: left(x.recoverAt) }),
          h('td', { class: 'td-right' }, btn('Versorgen', () => run(U.call('careRecover', x.id), 'Versorgt.'))))))) : h('div', { class: 'rm-empty', text: 'Keine.' }));
    }
    return panel(...kids);
  }

  // ---- Dienst-Fuhrpark -------------------------------------------------------
  function viewPool() {
    const d = S.data;
    const p = U.obj(d.pool);
    const rows = U.arr(p.entries).map((e) => h('tr', null,
      h('td', { text: e.label }), h('td', { text: e.job }), h('td', { text: e.type === 'animal' ? 'Pferd' : 'Wagen' }), h('td', { text: `${e.out} / ${e.maxOut}` }),
      h('td', { class: 'td-right' }, btn('Ausgeben', () => hideRun('poolOut', e.job, e.model), null, e.out >= e.maxOut ? { disabled: true } : null))));
    return panel(h('h2', { text: 'Dienst-Fuhrpark' }),
      h('table', { class: 'rm-table' }, h('thead', null, h('tr', null, ['Tier/Wagen', 'Betrieb', 'Art', 'Unterwegs', ''].map((x) => h('th', { text: x })))), h('tbody', null, rows)),
      U.arr(p.mine).length ? h('div', { class: 'actions' }, btn('Dienst-Tiere/-Wagen zurückgeben', () => run(U.call('poolReturn'), 'Zurückgegeben.'))) : null,
      h('div', { class: 'note', text: 'Nur im Dienst. Bei Dienstende oder Verbindungsabbruch wird alles automatisch zurückgebracht.' }));
  }

  // ---------------------------------------------------------------------------
  // Brandzeichen
  // ---------------------------------------------------------------------------
  function renderBrand() {
    const d = S.data;
    setFrame('small');
    setHead('Brandzeichen', []);
    setTabs([]);
    let kids;
    if (d.pool) kids = [h('div', { class: 'big', text: 'Dienstpferd' }), h('p', { text: `Eigentum: ${d.jobLabel}` })];
    else if (d.unbranded) kids = [h('div', { class: 'big', text: 'Kein Brandzeichen' }), h('p', { text: 'Ein Wildpferd oder ein Tier ohne Eintrag im Stallregister.' })];
    else if (d.foreign) {
      kids = [h('div', { class: 'big', text: `Brand Nr. ${d.id}` }), kv([['Rasse', d.breedLabel], ['Geschlecht', d.genderLabel], ['Alter', STAGE[d.stage] || d.stage]]),
        h('div', { class: 'small', text: 'Den Eigentümer kann nur das Gesetz im Stallregister nachschlagen.' })];
    } else {
      kids = [h('div', { class: 'big', text: `${d.name} · Nr. ${d.id}` }),
        d.stolen ? h('div', { class: 'stamp-big', text: 'ALS GESTOHLEN GEMELDET' }) : null,
        kv([['Eigentümer', d.ownerName], ['Rasse', d.breedLabel], ['Geschlecht', d.genderLabel], ['Alter', STAGE[d.stage] || d.stage], ['Heimatstall', d.stableLabel],
          ['Papiere', d.papers ? 'ausgestellt' : 'keine gültigen'], d.serial ? ['Register-Nr.', d.serial] : null]),
        U.arr(d.ailments).length ? h('div', { class: 'ails' }, U.arr(d.ailments).map((a) => badge(a.label, 'err'))) : null];
    }
    fill(panel(h('div', { class: 'brand-card' }, ...kids.filter(Boolean)), h('div', { class: 'actions' }, btn('Schließen', close, 'ghost'))));
  }

  // ---------------------------------------------------------------------------
  // Verteiler
  // ---------------------------------------------------------------------------
  function render() {
    if (!S.data) return;
    if (S.view === 'stable') renderStable();
    else if (S.view === 'brand') renderBrand();
  }
  function open(view, data) {
    if (view !== 'stable' && view !== 'brand') return;
    S.view = view;
    S.data = data || {};
    S.busy = false;
    S.offer = null;
    S.tab = view === 'stable' ? 'horses' : null;
    app.classList.remove('rm-hidden');
    render();
    setTimeout(() => content.focus(), 0);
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
  });
})();
