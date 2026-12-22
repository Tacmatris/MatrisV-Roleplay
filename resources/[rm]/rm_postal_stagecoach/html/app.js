/*
  rm_postal_stagecoach :: app.js
  Ansicht 'post' mit den Reitern Postfach, Schreiben, Lesen, Kutsche und Postdienst.
  Porto und Gebühren berechnet der Server; die Anzeige hier ist nur eine Vorschau. Alle Texte per textContent.
*/
(() => {
  'use strict';
  const U = window.RMUI;
  const { h, btn, badge, $ } = U;

  U.addReasons({
    not_at_counter: 'Ihr steht an keinem Postschalter.', not_at_stop: 'Ihr steht an keiner Kutschenhaltestelle.', box_failed: 'Postfach konnte nicht angelegt werden.',
    invalid_box: 'Ungültige Postfachnummer (z. B. VAL-104).', unknown_box: 'Dieses Postfach gibt es nicht.', text_too_short: 'Der Text ist zu kurz.',
    too_many_letters: 'Ihr habt in der letzten Stunde schon viele Briefe aufgegeben.', too_many_telegrams: 'Ihr habt in der letzten Stunde schon viele Telegramme aufgegeben.',
    too_many_words: 'Zu viele Wörter für ein Telegramm.', need_paper: 'Ihr braucht einen Bogen Papier.', no_route: 'Keine Postverbindung dorthin.',
    db_error: 'Die Post ist gerade überlastet.', too_many_parcels: 'Zu viele Pakete unterwegs.', nothing_selected: 'Nichts ausgewählt.',
    too_many_items: 'Zu viele verschiedene Gegenstände.', too_heavy: 'Zu schwer für ein Paket.', item_not_allowed: 'Das darf nicht verschickt werden.',
    item_changed: 'Das Inventar hat sich verändert.', inventory_unavailable: 'Inventar nicht verfügbar.', invalid_slot: 'Dieser Platz im Inventar ist leer.',
    wrong_office: 'Euer Postfach ist an einem anderen Amt.', box_empty: 'Das Postfach ist leer.', mail_changed: 'Die Sendung wurde schon bearbeitet.',
    mail_broken: 'Sendung fehlerhaft – bitte melden.', same_office: 'Euer Postfach ist schon hier.', invalid_mail: 'Ungültige Sendung.',
    own_telegram: 'Eigene Telegramme sendet ein Kollege.', no_intercept: 'Keine gültige Freigabe für eine Abschrift.', signoff_failed: 'Gegenzeichnung nicht möglich.',
    signoff_required: 'Dafür braucht es eine Gegenzeichnung.', bag_full: 'Die Tasche ist voll.', nothing_to_deliver: 'Nichts für Empfänger, die gerade da sind.',
    wrong_recipient: 'Diese Sendung ist nicht für diese Person.', recipient_full: 'Die Person kann nichts mehr tragen.', bag_empty: 'Die Tasche ist leer.',
    need_coach: 'Ihr müsst eine Postkutsche lenken.', nothing_to_load: 'Hier wartet keine Post auf die Kutsche.', nothing_for_here: 'Keine Post für dieses Amt im Sack.',
    too_fast: 'So schnell kann die Kutsche nicht hier sein.', invalid_destination: 'Ungültiges Ziel.', too_many_tickets: 'Ihr habt schon genug unbenutzte Fahrscheine.',
    document_failed: 'Fahrschein konnte nicht ausgestellt werden.', ticket_not_found: 'Fahrschein nicht gefunden.', ticket_forged: 'Dieser Fahrschein ist gefälscht.',
    ticket_invalid: 'Der Fahrschein ist nicht mehr gültig.', traveling: 'Ihr seid schon unterwegs.', target_too_far: 'Die Person ist zu weit weg.',
    invalid_target: 'Ungültige Person.', jobs_unavailable: 'Der Job-Creator ist nicht erreichbar.',
  });

  const S = { view: null, data: null, busy: false, tab: 'box', to: '', subject: '', text: '', courier: false, tg: '', pick: {}, letter: null, icBox: '', ic: null };
  const app = $('app');
  const frame = $('frame');
  const content = $('content');
  const panel = (...kids) => h('section', { class: 'panel rm-parchment' }, ...kids);
  const side = (...kids) => h('section', { class: 'panel side rm-parchment' }, ...kids);

  function hide() {
    S.view = null;
    S.data = null;
    S.prog = null;
    U.closeModal(null);
    progressEl.classList.add('rm-hidden');
    app.classList.add('rm-hidden');
  }
  function close() {
    if (!S.view) return;
    if (S.prog) U.post('po:cancel', {});
    hide();
    U.post('po:close', {});
  }
  $('btn-close').addEventListener('click', close);
  function fill(...kids) { content.replaceChildren(...[].concat(...kids).filter(Boolean)); }

  const progLabel = h('div', { class: 'pg-label' });
  const progFill = h('div', { class: 'pg-fill' });
  const progressEl = h('div', { class: 'progress-ov rm-parchment rm-hidden' }, progLabel, h('div', { class: 'pg-track' }, progFill),
    h('div', { class: 'row-inline', style: 'justify-content:center;margin-top:6px' }, btn('Abbrechen', () => U.post('po:cancel', {}), 'ghost')));
  frame.appendChild(progressEl);
  function showProgress(p) {
    S.prog = { ends: Date.now() + p.seconds * 1000, total: p.seconds * 1000 };
    progLabel.textContent = p.label;
    progressEl.classList.remove('rm-hidden');
    const tick = () => {
      if (!S.prog) return;
      const left = Math.max(0, S.prog.ends - Date.now());
      progFill.style.width = `${100 - (left / S.prog.total) * 100}%`;
      if (left > 0) requestAnimationFrame(tick);
    };
    tick();
  }
  function endProgress() { S.prog = null; progressEl.classList.add('rm-hidden'); }

  async function run(promise, okMsg) {
    if (S.busy) return { ok: false };
    S.busy = true;
    const r = await U.act(promise, null);
    S.busy = false;
    if (r.ok && r.data && typeof r.data === 'object' && S.view) {
      if (r.data.view) S.data = r.data.view;
      const res = r.data.result;
      if (res) U.toast([res.label, res.amount ? U.money(res.amount) : null].filter(Boolean).join(' · '), 'success');
      else if (okMsg) U.toast(okMsg, 'success');
      render();
    }
    return r;
  }

  const words = (s) => (String(s || '').trim().match(/\S+/g) || []).length;
  const statusBadge = (m) => badge(m.statusLabel, m.status === 'ready' ? 'ok' : (m.status === 'delivered' || m.status === 'collected') ? null : 'warn');

  function tabs() {
    const d = S.data;
    const o = d.office || {};
    const c = d.caps || {};
    const list = [];
    if (o.atCounter) list.push(['box', 'Postfach'], ['write', 'Schreiben']);
    list.push(['read', 'Lesen']);
    if (o.atCounter || o.atCoach || U.arr(d.tickets).length || c.drive) list.push(['coach', 'Kutsche']);
    if ((c.operate || c.intercept || c.deliver) && o.atCounter) list.push(['service', 'Postdienst']);
    if (!list.find(([k]) => k === S.tab)) S.tab = list[0][0];
    $('tabs').replaceChildren(...list.map(([k, l]) => h('button', {
      class: 'rm-tab' + (S.tab === k ? ' active' : ''), role: 'tab', 'aria-selected': S.tab === k ? 'true' : 'false', type: 'button', text: l,
      onclick: () => { S.tab = k; render(); },
    })));
  }

  // ---------------------------------------------------------------------------
  // Postfach
  // ---------------------------------------------------------------------------
  function mailList(list, sender) {
    if (!list.length) return h('p', { class: 'small', text: sender ? 'Nichts verschickt in den letzten Tagen.' : 'Nichts unterwegs.' });
    return h('table', { class: 'tbl' }, h('thead', null, h('tr', null, h('th', { text: 'Art' }), h('th', { text: sender ? 'An' : 'Von' }),
      h('th', { text: 'Betreff' }), h('th', { text: 'Stand' }))),
    h('tbody', null, ...list.map((m) => h('tr', null, h('td', { text: m.kindLabel }),
      h('td', null, h('div', { text: sender ? m.to : m.from }), h('div', { class: 'small', text: sender ? m.toOffice : m.fromOffice })),
      h('td', { text: m.subject || '–' }),
      h('td', null, statusBadge(m), (m.status === 'waiting' || m.status === 'queued') && m.eta ? h('div', { class: 'small', text: `ca. ${U.fmtDate(m.eta)}` }) : null,
        sender && m.fee ? h('div', { class: 'small', text: U.money(m.fee) }) : null)))));
  }

  function renderBox() {
    const d = S.data;
    const b = d.box;
    const here = d.office;
    const ready = U.arr(d.inbox).filter((m) => m.status === 'ready').length;
    fill(panel(h('h2', { text: here.label }),
      b ? h('div', { class: 'boxcard' }, h('span', { class: 'code', text: b.code }),
        h('div', null, h('div', { text: `Euer Postfach in ${b.officeLabel}` }), h('div', { class: 'small', text: 'Diese Nummer gebt Ihr Absendern als Anschrift.' }))) : null,
      h('div', { class: 'actions' },
        b && b.office === here.id ? btn(ready ? `Postfach leeren (${ready})` : 'Postfach leeren', () => run(U.call('collect')), '', ready ? {} : { disabled: true }) : null,
        b && b.office !== here.id ? btn(`Fach hierher verlegen (${U.money(d.prices.moveFee)})`, async () => {
          if (await U.confirm('Postfach verlegen', `Euer Fach ${b.code} zieht nach ${here.label}. Die Nummer bleibt.`, 'Verlegen')) run(U.call('moveBox'));
        }, 'ghost') : null),
      h('h3', { text: 'Eingang' }), mailList(U.arr(d.inbox), false)),
    side(h('h2', { text: 'Verschickt' }), mailList(U.arr(d.sent), true)));
  }

  // ---------------------------------------------------------------------------
  // Schreiben: Brief, Telegramm, Paket
  // ---------------------------------------------------------------------------
  function renderWrite() {
    const d = S.data;
    const p = d.prices;
    const toInp = U.inp(S.to, (v) => { S.to = v.toUpperCase(); }, { maxlength: '8', placeholder: 'z. B. VAL-104', style: 'width:140px', 'aria-label': 'Postfach des Empfängers' });
    const count = h('div', { class: 'counter', text: `${S.text.length} / ${p.maxText}` });
    const letter = h('div', { class: 'form' },
      U.field('Betreff', U.inp(S.subject, (v) => { S.subject = v; }, { maxlength: String(p.maxSubject) })),
      U.field('Text', h('textarea', { class: 'rm-input', rows: '7', maxlength: String(p.maxText), value: S.text,
        oninput: (e) => { S.text = e.target.value; count.textContent = `${S.text.length} / ${p.maxText}`; } })),
      count,
      p.courierEnabled ? U.chk(`Eilbote (+${U.money(p.courier)}): bringt den Brief persönlich, wenn der Empfänger unterwegs ist`, S.courier, (v) => { S.courier = v; render(); }) : null,
      p.needPaper ? h('div', { class: 'small', text: `Ein Bogen Papier wird gebraucht (dabei: ${d.paper}).` }) : null,
      h('div', { class: 'actions' }, btn(`Brief aufgeben (${U.money(p.postage + (S.courier ? p.courier : 0))})`, () => {
        if (!S.to) return U.toast('Bitte ein Postfach angeben.', 'error');
        run(U.call('sendLetter', S.to, S.subject, S.text, S.courier)).then((r) => { if (r.ok) { S.subject = ''; S.text = ''; render(); } });
      })));
    const wc = h('div', { class: 'counter' });
    const updWc = () => {
      const n = words(S.tg);
      wc.textContent = `${n} / ${p.maxWords} Wörter · ${U.money(Math.max(p.telegramMin, n * p.perWord))}`;
    };
    const tg = h('div', { class: 'form' },
      h('textarea', { class: 'rm-input telegram', rows: '3', maxlength: '320', value: S.tg, 'aria-label': 'Telegrammtext', oninput: (e) => { S.tg = e.target.value; updWc(); } }),
      wc,
      h('div', { class: 'actions' }, btn('Telegramm aufgeben', () => {
        if (!S.to) return U.toast('Bitte ein Postfach angeben.', 'error');
        run(U.call('sendTelegram', S.to, S.tg)).then((r) => { if (r.ok) { S.tg = ''; render(); } });
      })),
      h('div', { class: 'small', text: `${U.money(p.perWord)} je Wort, mindestens ${U.money(p.telegramMin)}. Ein Telegrafist morst es, sonst das Amt nach kurzer Zeit.` }));
    updWc();
    const inv = U.arr(d.inventory);
    let weight = 0;
    for (const it of inv) {
      const n = S.pick[it.slot] || 0;
      if (n > 0) weight += Math.round((it.weight / Math.max(1, it.count)) * n);
    }
    const parcel = h('div', { class: 'form' },
      inv.length ? h('div', { class: 'pick' }, ...inv.flatMap((it) => [
        h('input', { type: 'checkbox', checked: (S.pick[it.slot] || 0) > 0, 'aria-label': it.label, onchange: (e) => { S.pick[it.slot] = e.target.checked ? it.count : 0; render(); } }),
        h('span', { text: `${it.label} (${it.count})` }),
        U.num(S.pick[it.slot] || '', (v) => { S.pick[it.slot] = Math.max(0, Math.min(it.count, Math.round(Number(v) || 0))); }, { min: '0', max: String(it.count), step: '1', 'aria-label': `Menge ${it.label}` }),
      ])) : h('p', { class: 'small', text: 'Nichts zum Verschicken dabei.' }),
      h('div', { class: 'est', text: `${(weight / 1000).toFixed(1)} kg · ab ${U.money(p.parcel.base + Math.ceil(weight / 1000) * p.parcel.perKg)} zuzüglich ${U.money(p.parcel.perMinute)} je Streckenminute` }),
      h('div', { class: 'actions' }, btn('Paket aufgeben', () => {
        const picks = inv.filter((it) => (S.pick[it.slot] || 0) > 0).map((it) => ({ slot: it.slot, count: S.pick[it.slot] }));
        if (!S.to) return U.toast('Bitte ein Postfach angeben.', 'error');
        if (!picks.length) return U.toast('Bitte etwas auswählen.', 'error');
        run(U.call('sendParcel', S.to, picks)).then((r) => { if (r.ok) S.pick = {}; });
      })),
      h('div', { class: 'small', text: `Höchstens ${p.maxStacks} Posten und ${(p.maxWeight / 1000).toFixed(0)} kg. Abholung am Postfach des Empfängers.` }));
    fill(panel(h('h2', { text: 'Brief' }), h('div', { class: 'row-inline' }, h('span', { text: 'An Postfach' }), toInp), letter),
      side(h('h2', { text: 'Telegramm' }), tg, h('h2', { text: 'Paket' }), parcel));
  }

  // ---------------------------------------------------------------------------
  // Lesen
  // ---------------------------------------------------------------------------
  function renderRead() {
    const d = S.data;
    const list = U.arr(d.letters);
    const l = S.letter;
    let sheet = h('p', { class: 'small', text: 'Wählt einen Brief oder ein Telegramm.' });
    if (l) {
      sheet = h('div', { class: 'letter' + (l.stamped ? '' : ' nostamp') + (l.kind === 'telegram' ? ' telegram' : '') },
        h('div', { class: 'postmark', text: l.stamped ? `${l.office}\n${U.fmtDate(l.date)}` : '' }),
        l.stamped ? h('div', { class: 'head', text: `${l.kindLabel} von ${l.from}${l.fromBox ? ` (${l.fromBox})` : ''} an ${l.to}${l.subject ? ` – ${l.subject}` : ''}` }) :
          h('div', { class: 'head', text: `${l.label || 'Schriftstück'} – ohne Poststempel` }),
        h('div', { text: l.text || '' }));
    }
    fill(panel(h('h2', { text: 'Briefe & Telegramme' }), list.length ? h('ul', { class: 'list' }, ...list.map((x) => h('li', null,
      h('span', null, h('div', { text: x.label }), h('div', { class: 'small', text: x.description || '' })),
      btn('Lesen', async () => {
        const r = await U.act(U.call('read', x.slot), null);
        if (r.ok) { S.letter = r.data; render(); }
      }, 'ghost')))) : h('p', { class: 'small', text: 'Ihr tragt keine Post bei Euch.' })),
    side(sheet));
  }

  // ---------------------------------------------------------------------------
  // Kutsche: Fahrscheine, Einsteigen, Postsack
  // ---------------------------------------------------------------------------
  function renderCoach() {
    const d = S.data;
    const o = d.office || {};
    const parts = [h('h2', { text: o.label ? `Postkutsche ${o.label}` : 'Postkutsche' })];
    if (o.atCounter) {
      const fares = U.arr(d.fares);
      parts.push(h('h3', { text: 'Fahrscheine' }), fares.length ? h('table', { class: 'tbl' },
        h('thead', null, h('tr', null, h('th', { text: 'Ziel' }), h('th', { text: 'Fahrzeit' }), h('th', { text: '' }))),
        h('tbody', null, ...fares.map((f) => h('tr', null, h('td', { text: f.label }), h('td', { text: `${f.minutes} Min.` }),
          h('td', null, btn(U.money(f.price), () => run(U.call('buyTicket', f.id)), 'ghost')))))) : h('p', { class: 'small', text: 'Von hier fährt keine Kutsche.' }));
    }
    const tickets = U.arr(d.tickets);
    parts.push(h('h3', { text: 'Meine Fahrscheine' }), tickets.length ? h('div', { class: 'cards' }, ...tickets.map((t) => h('div', { class: 'card' },
      h('div', { class: 'name', text: `${t.fromLabel} → ${t.toLabel}` }),
      h('div', { class: 'meta', text: `${t.minutes} Min. · gültig bis ${U.fmtDate(t.validUntil)}` }),
      h('span', { class: 'stamp' + (t.status === 'valid' ? ' ok' : ' err'), text: t.statusLabel }),
      o.atCoach && t.status === 'valid' && t.from === o.id ? h('div', { class: 'actions' }, btn('Einsteigen', async () => {
        const r = await run(U.callT(20000, 'board', t.slot));
        if (r.ok) hide();
      })) : null))) : h('p', { class: 'small', text: 'Keine Fahrscheine.' }));
    let drive = null;
    if (d.caps && d.caps.drive) {
      const sack = U.arr(d.sack);
      drive = side(h('h2', { text: 'Postsack' }),
        h('div', { class: 'small', text: `${sack.length} / ${d.sackMax} Sendungen${o.atCoach ? ` · hier warten ${d.waitingHere || 0}` : ''}` }),
        d.inCoach ? null : h('div', { class: 'note warn', text: 'Laden und Abgeben nur vom Kutschbock einer Postkutsche aus.' }),
        o.atCoach ? h('div', { class: 'actions' }, btn('Post laden', () => run(U.call('loadMail'))), btn('Post abgeben', () => run(U.call('unloadMail')), 'ghost')) : null,
        sack.length ? h('ul', { class: 'list' }, ...sack.map((m) => h('li', null, h('span', { text: `${m.kindLabel} → ${m.toOffice}` }),
          m.readyAt > d.now ? h('span', { class: 'small', text: `frühestens ${U.fmtDate(m.readyAt)}` }) : badge('abgabebereit', 'ok')))) : null);
    }
    fill(panel(...parts), drive);
  }

  // ---------------------------------------------------------------------------
  // Postdienst: Telegraph, Zustelltasche, Abschrift
  // ---------------------------------------------------------------------------
  function renderService() {
    const d = S.data;
    const c = d.caps;
    const left = [];
    if (c.operate) {
      const q = U.arr(d.queue);
      left.push(h('h2', { text: 'Telegraph' }), q.length ? h('ul', { class: 'list' }, ...q.map((t) => h('li', null,
        h('span', null, h('div', { class: 'telegram', text: t.text }), h('div', { class: 'small', text: `${t.from} → ${t.to} (${t.toOffice}) · ${t.words} Wörter · ${U.fmtDate(t.created)}` })),
        t.own ? badge('eigenes') : btn('Morsen', () => run(U.call('transmit', t.id)))))) : h('p', { class: 'small', text: 'Keine Telegramme in der Warteschlange.' }));
    }
    if (c.deliver) {
      const bag = U.arr(d.bag);
      left.push(h('h2', { text: 'Zustelltasche' }), h('div', { class: 'small', text: `${bag.length} / ${d.bagMax}` }),
        h('div', { class: 'actions' }, btn('Tasche füllen', () => run(U.call('fillBag'))), bag.length ? btn('Tasche zurückgeben', () => run(U.call('returnBag')), 'ghost') : null),
        bag.length ? h('ul', { class: 'list' }, ...bag.map((m) => h('li', null,
          h('span', null, h('div', { text: `${m.kindLabel} an ${m.to}` }), h('div', { class: 'small', text: m.online ? `Empfänger: ${m.recipient}` : 'Empfänger gerade nicht da' })),
          btn('Übergeben', async () => {
            const n = await U.post('po:nearest', {});
            if (!n || !n.ok) return U.toast('Niemand in der Nähe.', 'error');
            run(U.call('handDeliver', m.id, n.target));
          }, 'ghost', m.online ? {} : { disabled: true })))) : null);
    }
    let right = null;
    if (c.intercept) {
      const g = d.intercept;
      right = side(h('h2', { text: 'Abschrift' }),
        h('div', { class: 'note warn', text: 'Telegramme eines Fachs abschreiben – nur mit Gegenzeichnung eines Marshals. Jeder Zugriff wird protokolliert.' }),
        h('div', { class: 'row-inline' }, U.inp(S.icBox, (v) => { S.icBox = v.toUpperCase(); }, { maxlength: '8', placeholder: 'Postfach', style: 'width:120px' }),
          btn('Freigabe anfragen', () => run(U.call('intercept', S.icBox)), 'ghost')),
        g ? h('div', null, h('div', { class: 'small', text: `Freigabe für ${g.box} bis ${U.fmtDate(g.untilAt)}` }),
          h('div', { class: 'actions' }, btn('Abschrift lesen', async () => {
            const r = await U.act(U.call('interceptRead'), null);
            if (r.ok) { S.ic = r.data; render(); }
          }))) : null,
        S.ic ? h('ul', { class: 'list' }, ...U.arr(S.ic.list).map((t) => h('li', null,
          h('span', null, h('div', { class: 'telegram', text: t.text }), h('div', { class: 'small', text: `${t.from} (${t.fromBox}) · ${t.office} · ${U.fmtDate(t.date)}` }))))) : null);
    }
    fill(panel(...left), right);
  }

  function render() {
    if (S.view !== 'post') return;
    const d = S.data;
    frame.className = 'frame rm-leather';
    $('po-title').textContent = d.office ? d.office.label : 'Post';
    $('po-sub').replaceChildren(...[
      d.box ? badge(`Fach ${d.box.code}`) : null,
      U.arr(d.inbox).some((m) => m.status === 'ready') ? badge('Post im Fach', 'ok') : null,
      d.caps && (d.caps.deliver || d.caps.drive || d.caps.operate) ? badge('Postdienst', 'ok') : null,
    ].filter(Boolean));
    tabs();
    if (S.tab === 'box') renderBox();
    else if (S.tab === 'write') renderWrite();
    else if (S.tab === 'coach') renderCoach();
    else if (S.tab === 'service') renderService();
    else renderRead();
  }

  function open(view, data) {
    U.closeModal(null);
    S.view = view;
    S.data = data || {};
    S.busy = false;
    S.pick = {};
    S.letter = null;
    S.ic = null;
    S.tab = S.data.tab || 'box';
    app.classList.remove('rm-hidden');
    render();
    setTimeout(() => content.focus(), 0);
  }

  U.installKeys({ isOpen: () => S.view !== null, close });
  U.onMessage({
    open: (m) => open(m.view, m.data),
    close: () => hide(),
    progress: (m) => showProgress(m.data || {}),
    progressEnd: () => endProgress(),
  });
})();
