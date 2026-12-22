/*
  rm_photography :: app.js
  Ansichten: 'studio' (Redaktion, Dunkelkammer, Portrait, Presseausweise), 'stand' (Zeitungsstand), 'reader' (eigene Zeitungen lesen),
  'album' (eigene Fotografien). Alle Werte kommen vom Server; Texte per textContent. Fotos sind Platzhalter mit Beschreibung.
*/
(() => {
  'use strict';
  const U = window.RMUI;
  const { h, btn, badge, $ } = U;

  U.addReasons({
    invalid_studio: 'Unbekanntes Studio.', not_at_studio: 'Ihr steht nicht an der richtigen Stelle im Studio.', no_exposed_plate: 'Keine belichtete Platte.',
    no_chemicals: 'Euch fehlen Entwicklerchemikalien.', plate_spoiled: 'Die Platte ist schon entwickelt oder verdorben.', invalid_photo: 'Ungültige Fotografie.',
    not_enough_money: 'Nicht genug Bargeld.', invalid_target: 'Niemand Passendes in der Nähe.', invalid_price: 'Ungültiger Preis.',
    customer_not_here: 'Die Kundschaft steht nicht am Portrait-Platz.', no_camera: 'Ihr habt keine Kamera dabei.', no_plate: 'Euch fehlt eine Fotoplatte.',
    customer_declined: 'Die Kundschaft hat abgelehnt.', customer_no_money: 'Die Kundschaft hat nicht genug Geld.', not_a_member: 'Nur für Mitglieder der Redaktion.',
    already_has_pass: 'Hat bereits einen gültigen Ausweis.', invalid_pass: 'Ungültiger oder schon widerrufener Ausweis.', invalid_headline: 'Die Schlagzeile ist zu kurz.',
    invalid_articles: 'Ungültige Artikel.', too_many_articles: 'Zu viele Artikel.', invalid_article: 'Jeder Artikel braucht Titel und mindestens 20 Zeichen Text.',
    no_articles: 'Mindestens ein Artikel.', invalid_photos: 'Ungültige Fotoauswahl.', too_many_photos: 'Zu viele Fotos.', photo_not_valid: 'Ein Foto ist nicht (mehr) gültig.',
    invalid_stand: 'Unbekannter Zeitungsstand.', not_at_stand: 'Ihr steht nicht am Zeitungsstand.', invalid_edition: 'Diese Ausgabe gibt es hier nicht.',
    no_edition: 'Es ist noch keine Ausgabe erschienen.', no_paper: 'Diese Zeitung habt Ihr nicht dabei.', busy: 'Gerade beschäftigt.', moved: 'Verwackelt – bewegt.',
    cancelled: 'Abgebrochen.',
  });

  const S = { open: false, view: null, data: null, tab: 'desk', busy: false, form: null, portrait: { target: null, price: 500 }, reading: null };
  const app = $('app');
  const content = $('content');
  const panel = (...kids) => h('section', { class: 'panel rm-parchment' }, ...kids);
  const side = (...kids) => h('section', { class: 'panel side rm-parchment' }, ...kids);
  const kv = (rows) => h('div', { class: 'kv' }, ...rows.flatMap(([k, v]) => [h('span', { text: k }), typeof v === 'object' && v ? v : h('span', { text: v ?? '–' })]));
  const fill = (...kids) => content.replaceChildren(...[].concat(...kids).filter(Boolean));
  const day = (ts) => new Date(Number(ts) * 1000).toLocaleDateString('de-DE', { day: '2-digit', month: 'long' });

  function hide() { S.open = false; S.view = null; S.data = null; S.reading = null; U.closeModal(null); app.classList.add('rm-hidden'); }
  function close() { if (!S.open) return; hide(); U.post('ph:close', {}); }
  $('btn-close').addEventListener('click', close);

  async function run(promise) {
    if (S.busy) return { ok: false };
    S.busy = true;
    render();
    const r = await U.act(promise, null);
    S.busy = false;
    if (r.ok && r.data && S.open) {
      if (r.data.view) S.data = Object.assign(r.data.view, { tab: S.tab });
      if (r.data.result) U.toast(r.data.result.label, 'success');
    }
    if (S.open) render();
    return r;
  }
  const dis = (cond) => (cond && !S.busy ? {} : { disabled: true });

  function plate(p, portrait) {
    return h('div', { class: 'plate' + (portrait ? ' portrait' : ''), role: 'img', 'aria-label': p.caption || p.subjects || 'Fotografie' }, '✦',
      h('div', { class: 'cap', text: p.caption || p.subjects || p.place || '' }));
  }

  function photoItem(p, extra) {
    return h('div', { class: 'item' }, plate(p, p.kind === 'portrait'),
      h('div', { class: 'meta' },
        h('div', { text: `${p.place || '–'} · ${p.taken ? U.fmtDate(p.taken) : ''}` }),
        h('div', { text: `Im Bild: ${p.subjects || 'niemand'}` }),
        h('div', { text: `Wetter: ${p.weather || '–'} · Fotograf: ${p.by || '–'}${p.copy ? ' · Abzug' : ''}` }),
        p.status !== 'valid' ? h('div', { class: 'warn', text: p.statusLabel || p.status }) : null),
      extra || null);
  }

  // ---------------------------------------------------------------------------
  // Studio
  // ---------------------------------------------------------------------------
  function renderDarkroom() {
    const d = S.data;
    if (!d.can.photograph) return fill(panel(h('h2', { text: 'Dunkelkammer' }), h('p', { class: 'small', text: 'Nur Fotografinnen und Fotografen der Redaktion dürfen hier entwickeln.' })));
    const plates = U.arr(d.exposed);
    fill(panel(h('h2', { text: 'Belichtete Platten' }),
      plates.length ? h('table', { class: 'tbl' }, h('tbody', null, ...plates.map((p) => h('tr', null, h('td', { text: `#${p.id}` }), h('td', { text: p.label || 'Platte' }),
        h('td', null, btn(S.busy ? 'Entwickelt …' : 'Entwickeln', () => run(U.callT(40000, 'pDevelop', d.studio, p.slot)), '', dis(d.chemicals > 0)))))))
        : h('p', { class: 'small', text: 'Ihr tragt keine belichteten Platten bei Euch.' }),
      h('h2', { text: 'Abzüge' }),
      U.arr(d.photos).filter((p) => p.status === 'valid').length
        ? h('div', { class: 'album' }, ...U.arr(d.photos).filter((p) => p.status === 'valid').map((p) => photoItem(p,
          btn(`Abzug (${U.money(d.limits.reprintFee)})`, () => run(U.callT(30000, 'pReprint', d.studio, p.serial)), 'ghost', dis(d.chemicals > 0)))))
        : h('p', { class: 'small', text: 'Für einen Abzug muss das Original im Inventar sein.' })),
    side(h('h2', { text: 'Vorrat' }), kv([['Chemikalien', String(d.chemicals)], ['Fotoplatten', String(d.plates)], ['Kamera', d.camera ? 'dabei' : 'fehlt']]),
      h('p', { class: 'small', text: 'Eine Platte entwickelt sich nur einmal. Bleibt still stehen, bis der Vorgang abgeschlossen ist.' })));
  }

  function renderPortrait() {
    const d = S.data;
    if (!d.can.photograph) return fill(panel(h('h2', { text: 'Portrait' }), h('p', { class: 'small', text: 'Portraits nimmt das Studio-Personal auf.' })));
    const F = S.portrait;
    const list = U.arr(d.customers);
    if (!list.find((c) => String(c.id) === String(F.target))) F.target = list[0] ? String(list[0].id) : null;
    fill(panel(h('h2', { text: 'Studio-Portrait' }),
      list.length ? h('div', { class: 'form' },
        U.field('Kundschaft am Portrait-Platz', U.sel(list.map((c) => ({ value: c.id, label: c.name })), F.target, (v) => { F.target = v; })),
        U.field(`Preis (${U.money(d.limits.priceMin)} – ${U.money(d.limits.priceMax)})`, U.moneyInp(F.price, (v) => { F.price = v; },
          { min: (d.limits.priceMin / 100).toFixed(2), max: (d.limits.priceMax / 100).toFixed(2) })),
        h('div', { class: 'actions' }, btn(S.busy ? 'Wartet auf Zustimmung …' : 'Portrait anbieten', () => run(U.callT(60000, 'pPortrait', d.studio, Number(F.target), F.price)), '',
          dis(F.target && d.plates > 0 && d.chemicals > 0 && d.camera))))
        : h('p', { class: 'small', text: 'Niemand steht am Portrait-Platz.' })),
    side(h('h2', { text: 'Ablauf' }), h('p', { class: 'small', text: 'Die Kundschaft stimmt zu und zahlt vorab. Misslingt die Aufnahme, gibt es das Geld zurück. Das fertige Portrait ist ein signiertes Dokument auf den Namen der Kundschaft.' }),
      kv([['Fotoplatten', String(d.plates)], ['Chemikalien', String(d.chemicals)]])));
  }

  function newForm(d) {
    return { headline: '', subline: '', articles: [{ title: '', body: '' }], photos: [], price: d.limits.paper.defaultPrice };
  }

  function renderDesk() {
    const d = S.data;
    const P = d.limits.paper;
    const editions = U.arr(d.editions);
    const list = panel(h('h2', { text: 'Letzte Ausgaben' }), editions.length
      ? h('table', { class: 'tbl' }, h('tbody', null, ...editions.map((e) => h('tr', null, h('td', { text: `Nr. ${e.number}` }), h('td', { text: e.headline }),
        h('td', { class: 'small', text: `${day(e.createdAt)} · ${e.by}` }), h('td', { class: 'td-right', text: `${e.sold} verkauft · ${U.money(e.price)}` })))))
      : h('p', { class: 'small', text: 'Noch keine Ausgabe.' }));
    if (!d.can.publish) return fill(list, side(h('h2', { text: 'Redaktion' }), h('p', { class: 'small', text: 'Ausgaben veröffentlicht die Chefredaktion.' })));
    const F = S.form || (S.form = newForm(d));
    const valid = U.arr(d.photos).filter((p) => p.status === 'valid');
    const arts = F.articles.map((a, i) => h('div', { class: 'notice' },
      U.field(`Artikel ${i + 1}: Titel`, U.inp(a.title, (v) => { a.title = v; }, { maxlength: P.titleMax })),
      U.field('Text', h('textarea', { class: 'rm-input', maxlength: P.bodyMax, oninput: (e) => { a.body = e.target.value; } }, a.body)),
      F.articles.length > 1 ? h('div', { class: 'actions' }, btn('Artikel entfernen', () => { F.articles.splice(i, 1); render(); }, 'ghost')) : null));
    fill(panel(h('h2', { text: 'Neue Ausgabe' }),
      h('div', { class: 'form' },
        U.field('Schlagzeile', U.inp(F.headline, (v) => { F.headline = v; }, { maxlength: P.headlineMax })),
        U.field('Unterzeile', U.inp(F.subline, (v) => { F.subline = v; }, { maxlength: P.sublineMax })),
        ...arts,
        F.articles.length < P.articles ? h('div', { class: 'actions' }, btn('Artikel hinzufügen', () => { F.articles.push({ title: '', body: '' }); render(); }, 'ghost')) : null,
        h('h3', { text: `Fotos (höchstens ${P.photos}, gültige Fotografien aus Eurem Inventar)` }),
        valid.length ? h('div', null, ...valid.map((p) => U.chk(`${p.place} – ${p.subjects || 'ohne Personen'}${p.caption ? ' – „' + p.caption + '“' : ''}`, F.photos.includes(p.serial), (on) => {
          if (on && !F.photos.includes(p.serial)) { if (F.photos.length >= P.photos) { U.toast(`Höchstens ${P.photos} Fotos.`, 'error'); render(); return; } F.photos.push(p.serial); }
          if (!on) F.photos = F.photos.filter((s) => s !== p.serial);
        }))) : h('p', { class: 'small', text: 'Keine Fotografien im Inventar.' }),
        U.field(`Preis (${U.money(P.priceMin)} – ${U.money(P.priceMax)})`, U.moneyInp(F.price, (v) => { F.price = v; }, { min: (P.priceMin / 100).toFixed(2), max: (P.priceMax / 100).toFixed(2) })),
        h('div', { class: 'actions' }, btn('Veröffentlichen', async () => {
          if (!(await U.confirm('Ausgabe veröffentlichen', 'Die Ausgabe erscheint sofort an allen Zeitungsständen und kann nicht mehr geändert werden.', 'Veröffentlichen'))) return;
          const r = await run(U.call('pPublish', d.studio, { headline: F.headline, subline: F.subline, articles: F.articles, photos: F.photos, price: F.price }));
          if (r.ok) { S.form = null; render(); }
        }, '', dis(true))))),
    list);
  }

  function renderPasses() {
    const d = S.data;
    if (!d.can.pass) return fill(panel(h('h2', { text: 'Presseausweise' }), h('p', { class: 'small', text: 'Ausweise stellt die Chefredaktion aus.' })));
    const STATUS = { valid: ['gültig', 'ok'], revoked: ['widerrufen', 'err'], expired: ['abgelaufen', 'warn'] };
    fill(panel(h('h2', { text: 'Ausstellen' }),
      U.arr(d.members).length ? h('table', { class: 'tbl' }, h('tbody', null, ...U.arr(d.members).map((m) => h('tr', null, h('td', { text: m.name + (m.self ? ' (Ihr)' : '') }),
        h('td', { text: m.role }), h('td', null, btn('Ausweis ausstellen', () => run(U.call('pIssuePass', d.studio, m.id)), '', dis(true)))))))
        : h('p', { class: 'small', text: 'Kein Redaktionsmitglied an der Theke.' })),
    panel(h('h2', { text: 'Ausgestellte Ausweise' }),
      h('table', { class: 'tbl' }, h('tbody', null, ...U.arr(d.passes).map((p) => h('tr', null, h('td', { text: p.holder }), h('td', { text: p.role }),
        h('td', { class: 'small', text: `bis ${U.fmtDate(p.validUntil)}` }), h('td', null, badge(...(STATUS[p.status] || [p.status]))),
        h('td', null, p.status === 'valid' ? btn('Widerrufen', async () => {
          if (await U.confirm('Ausweis widerrufen', `Der Ausweis von ${p.holder} wird ungültig.`, 'Widerrufen', true)) run(U.call('pRevokePass', d.studio, p.serial));
        }, 'danger') : null)))))));
  }

  // ---------------------------------------------------------------------------
  // Zeitung
  // ---------------------------------------------------------------------------
  function paperView(e, outlet, full) {
    const photos = U.arr(e.photos);
    return h('article', { class: 'paper' },
      h('div', { class: 'mast' }, h('div', { class: 'name', text: outlet }),
        h('div', { class: 'line' }, h('span', { text: `Nr. ${e.number}` }), h('span', { text: day(e.createdAt) + ' 1899' }), h('span', { text: U.money(e.price) }))),
      h('div', { class: 'head', text: e.headline }), e.subline ? h('div', { class: 'subhead', text: e.subline }) : null,
      photos.length ? h('div', { class: 'photos' }, ...photos.map((p) => plate(p, false))) : null,
      full ? h('div', { class: 'cols' }, ...U.arr(e.articles).map((a) => h('div', { class: 'art' }, h('h4', { text: a.title }), h('p', { text: a.body }))))
        : (e.teaser ? h('p', { class: 'small', text: `Außerdem: ${e.teaser} …` }) : null),
      full && e.by ? h('p', { class: 'small', text: `Verantwortlich: ${e.by}` }) : null);
  }

  function renderStand() {
    const d = S.data;
    fill(panel(h('h2', { text: 'Aktuelle Ausgabe' }), d.front ? paperView(d.front, d.outlet, false) : h('p', { class: 'small', text: 'Es ist noch keine Ausgabe erschienen.' }),
      d.front ? h('div', { class: 'actions' }, btn(`Kaufen (${U.money(d.front.price)})`, () => run(U.call('pBuy', d.stand, null)), '', dis(d.cash >= d.front.price))) : null),
    side(h('h2', { text: 'Ältere Ausgaben' }), kv([['Bargeld', U.money(d.cash)]]),
      h('table', { class: 'tbl' }, h('tbody', null, ...U.arr(d.archive).slice(d.front ? 1 : 0).map((e) => h('tr', null, h('td', { text: `Nr. ${e.number}` }),
        h('td', { class: 'small', text: e.headline }), h('td', null, btn(U.money(e.price), () => run(U.call('pBuy', d.stand, e.id)), 'ghost', dis(d.cash >= e.price)))))))));
  }

  async function readEdition(id) {
    const r = await run(U.call('pRead', id));
    if (r.ok && r.data && S.open) { S.reading = r.data; render(); }
  }

  function renderReader() {
    const d = S.data;
    if (S.reading) {
      return fill(h('div', { style: 'flex:1' }, h('div', { class: 'actions' }, btn('← Zurück', () => { S.reading = null; render(); }, 'ghost')), paperView(S.reading, S.reading.outlet, true)));
    }
    const list = U.arr(d.papers);
    fill(panel(h('h2', { text: 'Eure Zeitungen' }), list.length
      ? h('table', { class: 'tbl' }, h('tbody', null, ...list.map((p) => h('tr', null, h('td', { text: `Nr. ${p.number}` }), h('td', { text: p.headline }),
        h('td', null, p.status === 'valid' ? btn('Lesen', () => readEdition(p.edition), '', dis(true)) : badge(p.statusLabel || p.status, 'err'))))))
      : h('p', { class: 'small', text: 'Ihr tragt keine Zeitung bei Euch. Am Zeitungsstand gibt es die aktuelle Ausgabe.' })));
  }

  function renderAlbum() {
    const list = U.arr(S.data.photos);
    fill(panel(h('h2', { text: 'Eure Fotografien' }), list.length ? h('div', { class: 'album' }, ...list.map((p) => photoItem(p)))
      : h('p', { class: 'small', text: 'Keine Fotografien im Inventar. Belichtete Platten entwickelt das Studio.' })));
  }

  function render() {
    if (!S.open || !S.data) return;
    const d = S.data;
    let tabs = [];
    if (S.view === 'studio') {
      tabs = [['desk', 'Redaktion'], ['darkroom', 'Dunkelkammer'], ['portrait', 'Portrait']];
      if (d.can && d.can.pass) tabs.push(['passes', 'Presseausweise']);
      if (!tabs.find(([k]) => k === S.tab)) S.tab = 'desk';
    }
    $('tabs').replaceChildren(...tabs.map(([k, l]) => h('button', {
      class: 'rm-tab' + (S.tab === k ? ' active' : ''), role: 'tab', 'aria-selected': S.tab === k ? 'true' : 'false', type: 'button', text: l,
      onclick: () => { S.tab = k; render(); },
    })));
    const TITLES = { studio: d.label, stand: d.label, reader: d.outlet || 'Zeitung', album: 'Fotoalbum' };
    $('ph-title').textContent = TITLES[S.view] || '';
    $('ph-sub').replaceChildren(S.view === 'studio' ? badge(d.member ? 'Redaktion' : 'Gast', d.member ? 'ok' : null) : document.createTextNode(''));
    if (S.view === 'studio') ({ desk: renderDesk, darkroom: renderDarkroom, portrait: renderPortrait, passes: renderPasses }[S.tab])();
    else if (S.view === 'stand') renderStand();
    else if (S.view === 'reader') renderReader();
    else renderAlbum();
  }

  function open(view, data) {
    U.closeModal(null);
    S.open = true;
    S.view = view;
    S.data = data || {};
    S.tab = (data && data.tab) || 'desk';
    S.busy = false;
    S.reading = null;
    if (view !== 'studio') S.form = null;
    app.classList.remove('rm-hidden');
    render();
    setTimeout(() => content.focus(), 0);
  }

  U.installKeys({ isOpen: () => S.open, close });
  U.onMessage({ open: (m) => open(m.view, m.data), close: () => hide() });
})();
