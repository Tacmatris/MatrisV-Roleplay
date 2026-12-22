/*
  rm_church_legacy :: app.js
  Ansichten: 'desk' (Testament, Depot, Erbe, Ehe, Kirche, Amt) und 'grave' (Grabstelle).
  Personen werden nur aus der Liste der Anwesenden gewählt (Server prüft Nähe, Zustimmung und Rechte erneut).
*/
(() => {
  'use strict';
  const U = window.RMUI;
  const { h, btn, badge, $ } = U;

  U.addReasons({
    invalid_desk: 'Unbekanntes Pult.', not_at_desk: 'Ihr steht nicht am Pult.', deceased: 'Dieser Charakter ist verstorben.',
    no_heirs: 'Bitte mindestens einen Erben eintragen.', too_many_heirs: 'Zu viele Erben.', invalid_heir: 'Ungültiger Erbe.', self_heir: 'Ihr könnt Euch nicht selbst beerben.',
    duplicate_heir: 'Ein Erbe steht doppelt in der Liste.', invalid_share: 'Anteile müssen zwischen 1 und 100 % liegen.', shares_not_100: 'Die Anteile müssen zusammen 100 % ergeben.',
    heir_not_present: 'Ein gewählter Erbe steht nicht mehr bei Euch.', unknown_account: 'Unbekannte Kontonummer (nur persönliche Girokonten).',
    invalid_draft: 'Kein Entwurf vorhanden.', notary_not_present: 'Der Notar steht nicht bei Euch.', not_a_notary: 'Diese Person darf keine Testamente beglaubigen.',
    heir_as_witness: 'Erben dürfen nicht bezeugen oder beglaubigen.', declined: 'Abgelehnt.', witness_not_present: 'Ein Zeuge steht nicht bei Euch.',
    need_witnesses: 'Es braucht genau zwei Zeugen.', self_witness: 'Ihr könnt nicht Euer eigener Zeuge sein.', duplicate_witness: 'Zwei verschiedene Zeugen bitte.',
    need_clergy: 'Einer der Zeugen muss ein Geistlicher (im Dienst) sein.', no_testament: 'Kein gültiges Testament.', not_enough_money: 'Nicht genug Geld.',
    depot_locked: 'Das Depot ist gesperrt.', depot_full: 'Das Depot ist voll.', depot_changed: 'Das Depot hat sich geändert, bitte erneut.', nothing_selected: 'Nichts ausgewählt.',
    item_not_allowed: 'Dieser Gegenstand darf nicht ins Depot.', invalid_slot: 'Ungültiger Platz.', inventory_full: 'Ihr könnt das nicht tragen.', too_heavy: 'Zu schwer.',
    no_shop: 'Hier gibt es keinen Laden.', invalid_amount: 'Ungültiger Betrag.', nothing_to_collect: 'Nichts abzuholen.', partner_not_present: 'Die Brautleute müssen anwesend sein.',
    invalid_partner: 'Ungültige Person.', same_person: 'Zwei verschiedene Personen bitte.', same_player: 'Beide Charaktere gehören demselben Spieler.',
    already_married: 'Eine der Personen ist bereits verheiratet.', partner_no_money: 'Die Gebühr konnte nicht bezahlt werden.', not_married: 'Nicht verheiratet.',
    wrong_partner: 'Das ist nicht der Ehepartner.', not_executable: 'Dieser Nachlass kann nicht eröffnet werden.', too_early: 'Die Frist ist noch nicht abgelaufen.',
    estate_interrupted: 'Der Nachlass wurde unterbrochen und wird automatisch fortgesetzt.', no_capability: 'Dazu fehlt Euch das Recht (oder Ihr seid nicht im Dienst).',
    invalid_plot: 'Unbekannte Grabstelle.', not_at_grave: 'Ihr steht nicht am Grab.', not_deceased: 'Diese Person ist nicht für verstorben erklärt.',
    already_buried: 'Bereits beigesetzt.', no_coffin: 'Ihr braucht einen Sarg.', plot_taken: 'Die Grabstelle ist belegt.', empty_plot: 'Hier liegt niemand.',
    flower_cooldown: 'Ihr habt hier vor Kurzem Blumen niedergelegt.', no_flowers: 'Ihr habt keine Blumen dabei.', db_error: 'Fehler beim Speichern.',
  });

  const S = { open: false, view: null, data: null, tab: null, busy: false, nearby: [], draft: null, picks: {}, cash: {}, offset: 0 };
  const app = $('app');
  const content = $('content');
  const panel = (...kids) => h('section', { class: 'panel rm-parchment' }, ...kids);
  const side = (...kids) => h('section', { class: 'panel side rm-parchment' }, ...kids);
  const kv = (rows) => h('div', { class: 'kv' }, ...rows.flatMap(([k, v]) => [h('span', { text: k }), typeof v === 'object' && v ? v : h('span', { text: v ?? '–' })]));
  const fill = (...kids) => content.replaceChildren(...[].concat(...kids).filter(Boolean));
  const dis = (cond) => (cond && !S.busy ? {} : { disabled: true });
  const fmtDay = (ts) => ts ? new Date(Number(ts) * 1000).toLocaleDateString('de-DE') : '–';

  function hide() { S.open = false; S.view = null; S.data = null; U.closeModal(null); app.classList.add('rm-hidden'); }
  function close() { if (!S.open) return; hide(); U.post('cl:close', {}); }
  $('btn-close').addEventListener('click', close);

  async function run(promise, okMsg) {
    if (S.busy) return { ok: false };
    S.busy = true;
    render();
    const r = await promise;
    S.busy = false;
    if (r && r.ok && r.data && S.open) {
      if (r.data.view) { S.data = r.data.view; S.offset = (Number(S.data.now) || 0) - Math.floor(Date.now() / 1000); }
      const label = (r.data.result && r.data.result.label) || okMsg;
      if (label) U.toast(label, 'success');
    } else if (r && !r.ok) U.toast(U.reason(r.data), 'error');
    if (S.open) render();
    return r || { ok: false };
  }
  const ask = (name, ...args) => U.callT(60000, name, ...args);   // mit Zustimmung anderer (bis zu 2 Abfragen)

  async function loadNearby() {
    const r = await U.call('dNearby', S.data.desk);
    S.nearby = r && r.ok ? U.arr(r.data) : [];
    if (!S.nearby.length) U.toast('Niemand in Eurer Nähe.', 'info');
    render();
  }
  const personSel = (current, onchange, placeholder) => U.sel([{ value: '', label: placeholder || '– Person wählen –' }, ...S.nearby.map((p) => ({ value: p.id, label: `${p.name} (ID ${p.id})` }))],
    current, (v) => onchange(v === '' ? null : Number(v)));
  const nearbyBar = () => h('div', { class: 'actions' }, btn(S.nearby.length ? `Anwesende neu laden (${S.nearby.length})` : 'Anwesende laden', loadNearby, 'ghost small'));

  // ---------------------------------------------------------------------------
  // Testament
  // ---------------------------------------------------------------------------
  function testamentCard(t, title) {
    return h('div', { class: 'deed' }, h('div', { class: 'deed-head', text: title }),
      h('ul', { class: 'list' }, ...U.arr(t.heirs).map((x) => h('li', null, h('span', { text: x.name }), h('span', { text: `${x.share} %` })))),
      kv([['Depot an', t.boxHeir], ['Häuser an', t.houseHeir], ['Letzter Wunsch', t.wish || '–'],
        ['Beglaubigt', t.certifiedBy ? `${t.certifiedBy}, ${fmtDay(t.certifiedAt)}` : 'noch nicht'], ['Abschrift', t.serial || '–']]),
      t.text ? h('p', { class: 'deed-text', text: t.text }) : null);
  }

  function editor() {
    const d = S.data;
    const lim = d.limits;
    if (!S.draft) S.draft = { heirs: [], box: 0, house: 0, text: '', wish: '' };
    const f = S.draft;
    const total = f.heirs.reduce((a, x) => a + (Number(x.share) || 0), 0);
    const heirLabel = (x, i) => x.ref ? ((S.nearby.find((p) => p.id === x.ref) || {}).name || `ID ${x.ref}`) : (x.name || `Konto ${x.account || '?'}`) || `Erbe ${i + 1}`;
    const rows = f.heirs.map((x, i) => h('div', { class: 'heir-row' },
      x.kind === 'present' ? personSel(x.ref, (v) => { x.ref = v; render(); }) :
        h('div', { class: 'acct' }, U.inp(x.account, (v) => { x.account = v; }, { placeholder: 'Kontonummer', maxlength: 24 }), U.inp(x.name, (v) => { x.name = v; }, { placeholder: 'Name (Anzeige)', maxlength: 64 })),
      h('span', { class: 'share' }, U.num(x.share, (v) => { x.share = v; render(); }, { min: 1, max: 100, step: 1 }), ' %'),
      btn('✕', () => { f.heirs.splice(i, 1); f.box = 0; f.house = 0; render(); }, 'ghost small', { 'aria-label': 'Erben entfernen' })));
    const opts = f.heirs.map((x, i) => ({ value: i, label: heirLabel(x, i) }));
    return h('div', null, nearbyBar(),
      h('div', { class: 'heirs' }, ...rows),
      h('div', { class: 'actions' },
        btn('+ Anwesende Person', () => { f.heirs.push({ kind: 'present', ref: null, share: 0 }); render(); }, 'ghost', dis(f.heirs.length < lim.maxHeirs)),
        btn('+ Per Kontonummer', () => { f.heirs.push({ kind: 'account', account: '', name: '', share: 0 }); render(); }, 'ghost', dis(f.heirs.length < lim.maxHeirs))),
      h('div', { class: 'note' + (total === 100 ? '' : ' warn'), text: `Summe der Anteile: ${total} % (muss 100 % sein)` }),
      f.heirs.length ? h('div', { class: 'form two' }, U.field('Depot an', U.sel(opts, f.box, (v) => { f.box = Number(v); })), U.field('Häuser an', U.sel(opts, f.house, (v) => { f.house = Number(v); }))) : null,
      U.field(`Letzter Wille (bis ${lim.textMax} Zeichen)`, h('textarea', { class: 'rm-input', maxlength: lim.textMax, value: f.text, oninput: (e) => { f.text = e.target.value; } })),
      U.field(`Wunsch zur Beisetzung (bis ${lim.wishMax} Zeichen)`, U.inp(f.wish, (v) => { f.wish = v; }, { maxlength: lim.wishMax })),
      h('div', { class: 'actions' }, btn('Entwurf speichern', async () => {
        const heirs = f.heirs.map((x) => (x.kind === 'present' ? { ref: x.ref, share: x.share } : { account: (x.account || '').trim(), name: (x.name || '').trim(), share: x.share }));
        const r = await run(U.call('tSave', d.desk, { heirs, boxHeir: f.box + 1, houseHeir: f.house + 1, text: f.text, wish: f.wish }));
        if (r.ok) S.draft = null;
      }, '', dis(f.heirs.length > 0 && total === 100))));
  }

  function renderTestament() {
    const d = S.data;
    const lim = d.limits;
    const left = [];
    if (d.deceased) return fill(panel(h('h2', { text: 'Testament' }), h('div', { class: 'note warn', text: 'Dieser Charakter ist verstorben.' })));
    if (d.draft) {
      const c = S.cert || (S.cert = { notary: null, a: null, b: null });
      left.push(testamentCard(d.draft, 'Entwurf (noch nicht gültig)'),
        h('h3', { text: 'Beglaubigen' }), nearbyBar(),
        h('div', { class: 'form two' },
          h('div', null, U.field('Notar', personSel(c.notary, (v) => { c.notary = v; render(); })),
            btn(`Beim Notar beglaubigen (${U.money(lim.fee)})`, () => run(ask('tNotary', d.desk, c.notary)), '', dis(c.notary))),
          h('div', null, U.field('Zeuge 1', personSel(c.a, (v) => { c.a = v; render(); })), U.field('Zeuge 2', personSel(c.b, (v) => { c.b = v; render(); })),
            btn(`Mit Zeugen beglaubigen (${U.money(lim.fee)})`, () => run(ask('tWitness', d.desk, c.a, c.b)), '', dis(c.a && c.b && c.a !== c.b)))),
        h('p', { class: 'small', text: 'Zwei Zeugen, davon ein Geistlicher im Dienst. Erben dürfen weder bezeugen noch beglaubigen. Alle werden gefragt.' }),
        h('div', { class: 'actions' }, btn('Entwurf verwerfen', async () => { if (await U.confirm('Verwerfen', 'Den Entwurf verwerfen?', 'Verwerfen', true)) run(U.call('tDiscard', d.desk)); }, 'ghost danger', dis(true))));
    } else {
      left.push(h('h3', { text: d.valid ? 'Neues Testament aufsetzen' : 'Testament aufsetzen' }),
        h('p', { class: 'small', text: 'Erben sind anwesende Personen oder Inhaber eines persönlichen Girokontos. Ein neues gültiges Testament ersetzt das alte.' }), editor());
    }
    fill(panel(h('h2', { text: 'Testament' }), ...left),
      side(h('h2', { text: 'Gültiges Testament' }), d.valid ? testamentCard(d.valid, `Testament Nr. ${d.valid.id}`) : h('p', { class: 'small', text: 'Ihr habt kein gültiges Testament. Ohne Testament erbt der Ehepartner, sonst die Stadt.' }),
        d.valid ? h('div', { class: 'actions' }, btn('Widerrufen', async () => { if (await U.confirm('Widerruf', 'Das gültige Testament widerrufen? Die Abschrift wird ungültig.', 'Widerrufen', true)) run(U.call('tRevoke', d.desk)); }, 'danger', dis(true))) : null,
        h('p', { class: 'small', text: `Nach einer Todeserklärung wird der Nachlass frühestens nach ${lim.waitHours} Stunden eröffnet.` })));
  }

  // ---------------------------------------------------------------------------
  // Depot, Erbe
  // ---------------------------------------------------------------------------
  function renderDepot() {
    const d = S.data;
    const dep = d.depot;
    const inv = U.arr(d.inventory);
    const picked = Object.entries(S.picks).filter(([, n]) => n > 0).map(([slot, count]) => ({ slot: Number(slot), count }));
    fill(panel(h('h2', { text: 'Testamentsdepot' }), dep.locked ? h('div', { class: 'note warn', text: 'Das Depot ist gesperrt.' }) : null,
      h('p', { class: 'small', text: `Was hier liegt, erhält nach Eurem Tod der Depot-Erbe. Höchstens ${dep.maxStacks} Posten.` }),
      U.arr(dep.items).length ? h('ul', { class: 'list' }, ...dep.items.map((x) => h('li', null, h('span', { text: `${x.count}x ${x.label}` }),
        btn('Entnehmen', () => run(U.call('pWithdraw', d.desk, x.index, 0)), 'ghost small', dis(!dep.locked))))) : h('p', { class: 'small', text: 'Das Depot ist leer.' }),
      kv([['Bargeld im Depot', U.money(dep.cash)]]),
      h('div', { class: 'form two' },
        U.field('Bargeld einlegen ($)', U.moneyInp(S.cash.in, (v) => { S.cash.in = v; })),
        U.field('Bargeld entnehmen ($)', U.moneyInp(S.cash.out, (v) => { S.cash.out = v; }))),
      h('div', { class: 'actions' },
        btn('Einlegen', async () => { const r = await run(U.call('pDeposit', d.desk, picked, S.cash.in || 0)); if (r.ok) { S.picks = {}; S.cash.in = null; } }, '', dis(!dep.locked && (picked.length || S.cash.in > 0))),
        btn('Bargeld entnehmen', async () => { const r = await run(U.call('pWithdraw', d.desk, 0, S.cash.out || 0)); if (r.ok) S.cash.out = null; }, 'ghost', dis(!dep.locked && S.cash.out > 0)))),
    side(h('h2', { text: 'Euer Inventar' }), inv.length ? h('ul', { class: 'list inv' }, ...inv.map((it) => h('li', { class: it.allowed ? '' : 'off' },
      h('span', { text: `${it.count}x ${it.label}` }),
      it.allowed ? U.num(S.picks[it.slot] || 0, (v) => { S.picks[it.slot] = Math.max(0, Math.min(it.count, Number(v) || 0)); render(); }, { min: 0, max: it.count, step: 1, 'aria-label': `Anzahl ${it.label}` })
        : h('span', { class: 'small', text: 'nicht erlaubt' })))) : h('p', { class: 'small', text: 'Leer.' })));
  }

  function renderClaims() {
    const d = S.data;
    const list = U.arr(d.claims);
    fill(panel(h('h2', { text: 'Erbstücke zur Abholung' }), list.length ? h('div', { class: 'cards' }, ...list.map((c) => h('div', { class: 'card' },
      h('div', { class: 'name', text: `Aus dem Nachlass von ${c.from}` }), h('div', { class: 'meta', text: c.items || 'keine Gegenstände' }),
      c.cash ? h('div', { class: 'meta', text: `Bargeld: ${U.money(c.cash)}` }) : null, h('div', { class: 'meta', text: `Abholbar bis ${fmtDay(c.untilAt)}` }),
      h('div', { class: 'actions' }, btn('Abholen', () => run(U.call('cCollect', d.desk, c.id)), '', dis(true)))))) : h('p', { class: 'small', text: 'Für Euch liegt nichts bereit.' }),
    h('p', { class: 'small', text: `Kontoguthaben werden direkt überwiesen, Häuser direkt übertragen. Erbstücke verfallen nach ${d.limits.claimDays} Tagen.` })));
  }

  // ---------------------------------------------------------------------------
  // Ehe, Kirche
  // ---------------------------------------------------------------------------
  function renderMarriage() {
    const d = S.data;
    const lim = d.limits;
    const m = S.mar || (S.mar = { a: null, b: null, da: null, db: null });
    const parts = [panel(h('h2', { text: 'Ehe' }), d.marriage ? kv([['Verheiratet mit', d.marriage.partner], ['Seit', fmtDay(d.marriage.since)]]) : h('p', { class: 'small', text: 'Ihr seid nicht verheiratet.' }),
      h('p', { class: 'small', text: `Trauung: ${U.money(lim.marriageFee)} (zahlt die erste Person). Scheidung: ${U.money(lim.divorceFee)}${lim.unilateral ? ', einseitig doppelt' : ''}.` }))];
    if (d.can.marry || d.can.divorce) {
      parts.push(side(h('h2', { text: 'Amtshandlung' }), nearbyBar(),
        d.can.marry ? h('div', null, h('h3', { text: 'Trauung' }), U.field('Person 1', personSel(m.a, (v) => { m.a = v; render(); })), U.field('Person 2', personSel(m.b, (v) => { m.b = v; render(); })),
          btn('Trauen', () => run(ask('mMarry', d.desk, m.a, m.b)), '', dis(m.a && m.b && m.a !== m.b))) : null,
        d.can.divorce ? h('div', null, h('h3', { text: 'Scheidung' }), U.field('Antragsteller', personSel(m.da, (v) => { m.da = v; render(); })),
          U.field('Ehepartner (optional)', personSel(m.db, (v) => { m.db = v; render(); }, '– nicht anwesend (einseitig) –')),
          btn('Scheiden', async () => { if (await U.confirm('Scheidung', m.db ? 'Einvernehmliche Scheidung durchführen?' : 'Einseitige Scheidung (doppelte Gebühr) durchführen?', 'Scheiden', true)) run(ask('mDivorce', d.desk, m.da, m.db)); }, 'danger', dis(m.da && m.da !== m.db))) : null));
    }
    fill(parts);
  }

  function renderChurch() {
    const d = S.data;
    const lim = d.limits;
    const shop = U.arr(d.shop);
    const qty = S.qty || (S.qty = {});
    fill(shop.length ? panel(h('h2', { text: 'Kirchenladen' }), h('ul', { class: 'list' }, ...shop.map((s) => h('li', null, h('span', { text: `${s.label} – ${U.money(s.price)}` }),
      h('span', { class: 'row' }, U.num(qty[s.item] || 1, (v) => { qty[s.item] = Math.max(1, Math.min(10, Number(v) || 1)); }, { min: 1, max: 10, step: 1, 'aria-label': `Anzahl ${s.label}` }),
        btn('Kaufen', () => run(U.call('sBuy', d.desk, s.item, qty[s.item] || 1)), 'small', dis(true))))))) : null,
    side(h('h2', { text: 'Spende' }), kv([['Euer Bargeld', U.money(d.cash)]]),
      U.field('Betrag ($)', U.moneyInp(S.cash.don, (v) => { S.cash.don = v; })),
      h('div', { class: 'actions' }, btn('Spenden', async () => { const r = await run(U.call('sDonate', d.desk, S.cash.don)); if (r.ok) S.cash.don = null; }, '', dis(S.cash.don >= lim.donationMin && S.cash.don <= lim.donationMax))),
      h('p', { class: 'small', text: `Zwischen ${U.money(lim.donationMin)} und ${U.money(lim.donationMax)}.` })));
  }

  function renderOffice() {
    const d = S.data;
    const o = d.official || { estates: [], unburied: [] };
    fill(panel(h('h2', { text: 'Offene Nachlässe' }), U.arr(o.estates).length ? h('table', { class: 'tbl' },
      h('thead', null, h('tr', null, ...['Verstorben', 'Erklärt', 'Grundlage', 'Frühestens', ''].map((x) => h('th', { text: x })))),
      h('tbody', null, ...o.estates.map((e) => h('tr', null, h('td', { text: e.name }), h('td', { text: fmtDay(e.declaredAt) }),
        h('td', { text: e.testament ? 'Testament' : (e.spouse ? 'Ehepartner' : 'erblos (Stadt)') }), h('td', { text: U.fmtDate(e.manualAt) }),
        h('td', null, d.can.execute ? btn('Eröffnen', async () => { if (await U.confirm('Nachlass eröffnen', `Nachlass von ${e.name} jetzt verteilen?`, 'Eröffnen')) run(U.call('xExecute', d.desk, e.cid)); }, 'small', dis(e.ready && e.status === 'declared')) : null))))) :
      h('p', { class: 'small', text: 'Keine offenen Nachlässe.' }),
    h('p', { class: 'small', text: 'Ohne Notar werden Nachlässe nach Fristablauf automatisch eröffnet.' })),
    side(h('h2', { text: 'Noch nicht beigesetzt' }), U.arr(o.unburied).length ? h('ul', { class: 'list' }, ...o.unburied.map((x) => h('li', null, h('span', { text: x.name }), h('span', { class: 'small', text: fmtDay(x.declaredAt) })))) :
      h('p', { class: 'small', text: 'Niemand.' }), h('p', { class: 'small', text: 'Beerdigungen werden an einer freien Grabstelle mit einem Sarg durchgeführt.' })));
  }

  // ---------------------------------------------------------------------------
  // Grab
  // ---------------------------------------------------------------------------
  function renderGrave() {
    const d = S.data;
    if (d.grave) {
      const g = d.grave;
      return fill(panel(h('div', { class: 'stone' }, h('div', { class: 'cross', text: '✝' }), h('div', { class: 'g-name', text: g.name }),
        h('div', { class: 'g-date', text: `† ${fmtDay(g.died)}` }), g.epitaph ? h('div', { class: 'g-epi', text: g.epitaph }) : null),
      kv([['Beigesetzt', `${fmtDay(g.buried)} durch ${g.by || '–'}`], ['Blumen niedergelegt', String(g.flowers)]]),
      h('div', { class: 'actions' }, btn(`Blumen niederlegen (${d.flowerItem})`, () => run(U.call('gFlower', d.plot)), '', dis(g.canFlower && d.hasFlowers))),
      !d.hasFlowers ? h('p', { class: 'small', text: `Ihr braucht ${d.flowerItem} (Kirchenladen).` }) : null,
      !g.canFlower ? h('p', { class: 'small', text: `Ihr könnt hier alle ${d.limits.flowerHours} Stunden Blumen niederlegen.` }) : null));
    }
    if (!d.funeral) return fill(panel(h('h2', { text: 'Freie Grabstelle' }), h('p', { class: 'small', text: 'Beisetzungen nimmt ein Geistlicher im Dienst vor.' })));
    const f = S.fun || (S.fun = { cid: '', epitaph: '' });
    const list = U.arr(d.funeral.unburied);
    fill(panel(h('h2', { text: 'Beisetzung' }), !d.funeral.coffin ? h('div', { class: 'note warn', text: `Ihr braucht einen ${d.funeral.coffinItem}.` }) : null,
      list.length ? h('div', { class: 'form' },
        U.field('Verstorbene Person', U.sel([{ value: '', label: '– wählen –' }, ...list.map((x) => ({ value: x.cid, label: `${x.name} († ${fmtDay(x.declaredAt)})` }))], f.cid, (v) => { f.cid = v; render(); })),
        U.field(`Grabinschrift (bis ${d.limits.epitaphMax} Zeichen)`, U.inp(f.epitaph, (v) => { f.epitaph = v; }, { maxlength: d.limits.epitaphMax })),
        h('div', { class: 'actions' }, btn('Beisetzen', async () => {
          const who = list.find((x) => x.cid === f.cid);
          if (await U.confirm('Beisetzung', `${who ? who.name : ''} hier beisetzen? Der Sarg wird verbraucht.`, 'Beisetzen')) { const r = await run(U.call('gBury', d.plot, f.cid, f.epitaph)); if (r.ok) S.fun = null; }
        }, '', dis(f.cid && d.funeral.coffin)))) : h('p', { class: 'small', text: 'Niemand wartet auf eine Beisetzung.' })));
  }

  // ---------------------------------------------------------------------------
  function render() {
    if (!S.open || !S.data) return;
    const d = S.data;
    let tabs = [];
    if (S.view === 'desk') {
      tabs = [['testament', 'Testament'], ['depot', 'Depot'], ['claims', 'Erbe' + (U.arr(d.claims).length ? ` (${d.claims.length})` : '')], ['marriage', 'Ehe'], ['church', 'Kirche']];
      if (d.official) tabs.push(['office', 'Amt']);
    }
    if (tabs.length && !tabs.find(([k]) => k === S.tab)) S.tab = tabs[0][0];
    $('tabs').replaceChildren(...tabs.map(([k, l]) => h('button', {
      class: 'rm-tab' + (S.tab === k ? ' active' : ''), role: 'tab', 'aria-selected': S.tab === k ? 'true' : 'false', type: 'button', text: l,
      onclick: () => { S.tab = k; render(); },
    })));
    $('cl-title').textContent = S.view === 'grave' ? d.cemetery : d.label;
    const sub = [];
    if (S.view === 'desk' && d.valid) sub.push(badge('Testament hinterlegt', 'ok'));
    if (S.view === 'desk' && d.marriage) sub.push(badge('Verheiratet'));
    $('cl-sub').replaceChildren(...sub);
    if (S.view === 'grave') return renderGrave();
    ({ testament: renderTestament, depot: renderDepot, claims: renderClaims, marriage: renderMarriage, church: renderChurch, office: renderOffice }[S.tab])();
  }

  function open(view, data) {
    U.closeModal(null);
    Object.assign(S, { open: true, view, data: data || {}, tab: null, busy: false, nearby: [], draft: null, picks: {}, cash: {}, cert: null, mar: null, fun: null, qty: null });
    S.offset = (Number(S.data.now) || Math.floor(Date.now() / 1000)) - Math.floor(Date.now() / 1000);
    app.classList.remove('rm-hidden');
    render();
    setTimeout(() => content.focus(), 0);
  }

  U.installKeys({ isOpen: () => S.open, close });
  U.onMessage({ open: (m) => open(m.view, m.data), close: () => hide() });
})();
