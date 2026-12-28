/* matrisv.org: Browser mit eigenen Seiten des Servers, den Webseiten der Fraktionen und der Suchmaschine Matrose.
   Matrose fragt server/modules/search.lua. Echte Webseiten öffnen sich im iframe, sofern sie das erlauben,
   sonst am PC des Spielers oder über den QR-Code am Handy. */
(() => {
  const U = T.ui, D = T.data, HOME = 'matrisv.org', FIND = 'matrisv.org/suche?q=';
  const PAGES = {
    'matrisv.org/regeln': ['Regelwerk', 'shield-check', () => html`<h1>Regelwerk</h1>${[['Rollenspiel', 'Spiele deinen Charakter durchgehend. Reale Themen gehören nicht ins Spiel.'], ['Wissen', 'Nutze nur, was dein Charakter im Spiel erfahren hat. Streams und Discord zählen nicht dazu.'], ['Leben', 'Dein Charakter hängt an seinem Leben. Reagiere auf Waffen und Unfälle glaubwürdig.'], ['Konflikte', 'Kein grundloses Töten. Jeder Konflikt braucht eine Vorgeschichte.'], ['Technik', 'Bugs meldest du im Forum. Ausnutzen führt zum Ausschluss.']].map(([h, t]) => html`<h2>${h}</h2><p>${t}</p>`)}<p class="muted small">Platzhaltertext. Den echten Inhalt trägst du in js/apps/browser.js ein.</p>`],
    'matrisv.org/wiki': ['Server-Wiki', 'compass', () => html`<h1>Server-Wiki</h1>${[['Erste Schritte', 'Hol dir im Rathaus einen Job und in der Legion Garage dein Fahrzeug.'], ['Tablet laden', 'Im Fahrzeug mit laufendem Motor oder an einer Ladestation. Unter 15 % schaltet es in den Stromsparmodus.'], ['Tablet verloren', 'Öffne die Ausweis-App auf einem anderen Tablet und wähle Wo ist?.'], ['Laufen mit Tablet', 'Halte Alt gedrückt. In den Einstellungen kannst du auf Umschalten wechseln.']].map(([h, t]) => html`<h2>${h}</h2><p>${t}</p>`)}`],
    'matrisv.org/rathaus': ['Rathaus', 'bank', () => html`<h1>Rathaus Los Santos</h1><p>Geöffnet Montag bis Samstag, 10 bis 22 Uhr. Ausweise, Gewerbe und Eheschließungen.</p><h2>Freie Stellen</h2><p>Busfahrer, Müllabfuhr, Postdienst. Bewirb dich per Mail an jobs@stadt.ls.</p>${U.btn('Mail schreiben', { act: 'mail' }, { kind: 'pri' })}`],
    'matrisv.org/forum': ['Forum', 'megaphone', () => html`<h1>Forum</h1><div class="list">${[['Suche Mitfahrer für den Trackday', 'Teo Marin', 12], ['Verkaufe Karin Sultan, 46.000 km', 'Yara Lindholm', 5], ['Ideen für das Straßenfest', 'Ben Achter', 31]].map(([t, a, n]) => U.row({ title: t, sub: a, val: `${n} Antworten` }))}</div>`],
  };
  // Diese Seiten verbieten die Anzeige in fremden Fenstern immer
  const NOFRAME = /(^|\.)(google\.[a-z.]+|youtube\.com|facebook\.com|instagram\.com|x\.com|twitter\.com|tiktok\.com|discord\.(com|gg)|twitch\.tv|reddit\.com|github\.com|amazon\.[a-z.]+|ebay\.[a-z.]+|paypal\.com|netflix\.com|linkedin\.com|whatsapp\.com|steampowered\.com|steamcommunity\.com|spotify\.com|duckduckgo\.com)$/;

  const parse = u => { try { return new URL(u); } catch { return null; } };
  T.host = u => (parse(u)?.hostname || u).replace(/^www\./, '');
  T.links = () => (T.has('links') && D.links?.list) || [];
  // Öffnet den richtigen Browser auf dem PC des Spielers
  T.openExternal = u => {
    if (!/^https?:$/.test(parse(u)?.protocol)) return;
    if (T.inGame) { if (window.invokeNative) window.invokeNative('openUrl', u); else return T.toast('Dein FiveM kann den Browser nicht öffnen. Nutze den QR-Code.', 'bad'); }
    else window.open(u, '_blank', 'noopener');
    T.toast('Im Browser am PC geöffnet');
  };
  // YouTube-Videos haben eine eigene Adresse zum Einbetten
  const frameUrl = u => {
    const x = parse(u), h = x.hostname.replace(/^(www|m)\./, ''), id = h === 'youtu.be' ? x.pathname.slice(1) : h === 'youtube.com' ? x.searchParams.get('v') || (x.pathname.match(/^\/(?:shorts|embed)\/([\w-]+)/) || [])[1] : '';
    if (/^[\w-]{6,20}$/.test(id || '')) return `https://www.youtube-nocookie.com/embed/${id}`;
    return x.protocol !== 'https:' || NOFRAME.test(x.hostname) ? '' : u;
  };
  // Eingabe in der Adresszeile: eigene Seite, echte Adresse oder Suche
  const resolve = v => {
    v = v.trim(); if (!v) return '';
    const own = v.replace(/^https?:\/\//i, '').replace(/^www\./i, '').replace(/\/$/, '');
    if (/^matrisv\.org($|\/)/i.test(own)) return own.startsWith(FIND) ? own : own.toLowerCase();
    if (/^https?:\/\/\S+$/i.test(v) && parse(v)) return parse(v).href;
    if (/^[^\s/]+\.[a-zäöü]{2,}([/?#:]\S*)?$/i.test(v) && parse('https://' + v)) return parse('https://' + v).href;
    return FIND + v;
  };

  const found = {}; // Suchergebnisse je Suchbegriff, solange das Tablet läuft
  const search = async (c, q) => {
    if (found[q] && !found[q].error) return;
    found[q] = { busy: true };
    const r = await T.api('web:search', { q });
    if (r.demo) found[q] = { source: 'demo', results: [] };
    else if (r.ok) found[q] = { source: r.source, results: Object.values(r.results || []), info: r.info, related: Object.values(r.related || []), more: r.more, page: 1 };
    else found[q] = { error: r.message || 'Matrose erreicht das Internet gerade nicht.' };
    if (cur(c) === FIND + q) c.render();
  };
  const more = async (c, q) => {
    const f = found[q]; if (!f || f.loading) return;
    f.loading = true; c.render();
    const r = await T.run('web:search', { q, page: f.page + 1 });
    f.loading = false;
    if (r) { const known = new Set(f.results.map(x => x.url)); f.page++; f.more = r.more; f.results.push(...Object.values(r.results || []).filter(x => !known.has(x.url))); }
    if (cur(c) === FIND + q) c.render();
  };
  const cur = c => c.s.hist[c.s.pos];
  const show = c => { const i = T.$('input[name=url]', c.el); if (i) { i._dirty = false; i.blur(); } T.$$('input[name=q]', c.el).forEach(e => { e._dirty = false; }); const u = cur(c); if (u.startsWith(FIND)) search(c, u.slice(FIND.length)); c.render(); };
  const go = (c, v) => { const u = resolve(v); if (!u) return; if (u !== cur(c)) { c.s.hist = [...c.s.hist.slice(0, c.s.pos + 1), u].slice(-50); c.s.pos = c.s.hist.length - 1; } show(c); };

  const bar = (q, big) => html`<form class="mt-bar ${big ? 'big' : ''}" data-submit="find">${T.icon('ui:magnifying-glass')}<input name="q" value="${q}" placeholder="Im ganzen Internet suchen" aria-label="Mit Matrose suchen" autocomplete="off" maxlength="200">${U.btn('Suchen', {}, { type: 'submit', kind: 'pri' })}</form>`;
  const siteRow = l => U.row({ lead: U.avatar(l.label), title: l.title, sub: `${l.label}, ${T.host(l.url)}`, chev: true, data: { act: 'nav', url: l.url } });

  const home = () => html`<div class="mt-hero"><h1>${T.icon('anchor')}Matrose</h1>${bar('', true)}</div>
    <div class="mt-page"><div class="web-tiles">${Object.entries(PAGES).map(([u, [l, i]]) => html`<button data-act="nav" data-url="${u}">${T.icon(i)}<b>${l}</b></button>`)}</div>
    ${T.links().length > 0 && U.group('Webseiten aus Los Santos', T.links().map(siteRow))}</div>`;

  const results = q => {
    const r = found[q] || { busy: true }, l = q.toLowerCase(), hit = (...a) => a.some(x => x.toLowerCase().includes(l));
    const own = [...Object.entries(PAGES).filter(([, p]) => hit(p[0])).map(([u, p]) => U.row({ icon: p[1], tint: '#17395c', title: p[0], sub: u, chev: true, data: { act: 'nav', url: u } })), ...T.links().filter(x => hit(x.title, x.label, x.url)).map(siteRow)];
    const pc = html`<div class="mt-more"><p class="muted small">${r.source === 'wiki' ? 'Diese Treffer stammen aus Wikipedia. Die ganze Websuche öffnet sich am PC.' : r.source === 'demo' ? 'Diese Vorschau ist nicht mit der Websuche verbunden. Im Spiel stehen hier die Treffer aus dem Internet.' : 'Nicht dabei, was du suchst?'}</p>${U.btn('Am PC weitersuchen', { act: 'ext', url: 'https://www.google.com/search?q=' + encodeURIComponent(q) }, { icon: 'ui:arrow-square-out' })}</div>`;
    return html`<div class="mt-head"><b>${T.icon('anchor')}Matrose</b>${bar(q)}</div><div class="mt-page">
      ${own.length > 0 && U.group('In Los Santos', own)}
      ${r.busy ? html`<div class="mt-wait" role="status">${T.icon('anchor')}<span>Matrose sucht nach „${q}“</span></div>`
        : r.error ? U.empty('warning-circle', 'Suche nicht möglich', r.error, U.btn('Noch einmal suchen', { act: 'again' }, { kind: 'pri' }))
        : html`${r.info && html`<div class="mt-info">${r.info.kind && html`<small>${r.info.kind}</small>`}<h2>${r.info.title}</h2>${r.info.text && html`<p>${r.info.text}</p>`}${r.info.url && U.btn(T.host(r.info.url), { act: 'nav', url: r.info.url }, { icon: 'compass' })}</div>`}${r.results.map(x => html`<button class="mt-hit" data-act="nav" data-url="${x.url}"><small>${T.host(x.url)}</small><b>${x.title || T.host(x.url)}</b><p>${x.text}</p></button>`)}${!r.results.length && r.source !== 'demo' && U.empty('compass', 'Nichts gefunden', `Zu „${q}“ gibt es keine Treffer. Versuch es mit anderen Wörtern.`)}${r.more && html`<div class="mt-next">${U.btn(r.loading ? 'Matrose sucht weiter' : 'Mehr Treffer', { act: 'more' })}</div>`}${r.related?.length > 0 && html`<div class="mt-rel"><h3>Ähnliche Suchen</h3>${r.related.map(x => U.btn(x, { act: 'find', q: x }, { icon: 'ui:magnifying-glass' }))}</div>`}${pc}`}</div>`;
  };

  const outs = u => html`${U.btn('Am PC öffnen', { act: 'ext', url: u }, { icon: 'ui:arrow-square-out' })}${U.btn('QR-Code', { act: 'qr', url: u }, { icon: 'qr-code' })}`;
  const web = u => {
    const f = frameUrl(u);
    return f ? html`<div class="web-real">${T.mount('frame', f, { url: f, name: T.host(u) }, 'frame')}<div class="web-foot"><span>Bleibt die Seite leer, erlaubt sie keine Anzeige im Tablet.</span>${outs(u)}</div></div>`
      : html`<div class="web-out">${T.qr(u)}<h2>${T.host(u)}</h2><p class="muted">Diese Seite lässt sich nicht im Tablet anzeigen. Scanne den Code mit deinem Handy oder öffne sie am PC.</p>${U.btn('Am PC öffnen', { act: 'ext', url: u }, { kind: 'pri', icon: 'ui:arrow-square-out' })}</div>`;
  };

  T.app({
    id: 'browser', name: 'matrisv.org', icon: 'compass', tint: 'linear-gradient(#45b0c9,#1b6a90)', local: true, state: () => ({ hist: [HOME], pos: 0 }),
    param: (c, p) => { if (p.url) go(c, p.url); },
    // Echte Webseiten nicht neu zeichnen, wenn im Hintergrund Daten eintreffen: Das iframe würde neu laden
    hold: c => /^https?:/.test(cur(c)),
    view: c => {
      const u = cur(c), p = PAGES[u], real = /^https?:/.test(u), q = u.startsWith(FIND) ? u.slice(FIND.length) : null;
      const body = u === HOME ? home() : q != null ? results(q) : p ? html`<div class="webpage">${p[2]()}</div>` : real ? web(u) : U.empty('compass', 'Seite nicht gefunden', `Unter ${u} gibt es keine Seite.`, U.btn('Zur Startseite', { act: 'nav', url: HOME }, { kind: 'pri' }));
      return html`<div class="pane"><header class="nav web-nav">${U.ibtn('ui:caret-left', 'Zurück', { act: 'hist', n: -1 })}${U.ibtn('ui:caret-right', 'Vorwärts', { act: 'hist', n: 1 })}<form data-submit="open" style="flex:1"><input class="inp" name="url" value="${u}" aria-label="Adresse oder Suchbegriff" autocomplete="off"></form>${U.ibtn('ui:house', 'Startseite', { act: 'nav', url: HOME })}</header><div class="body ${p || !(u === HOME || q != null || real) ? '' : 'flush'}" data-scroll="${u}">${body}</div></div>`;
    },
    actions: {
      nav: (c, d) => go(c, d.url), open: (c, d) => go(c, d.url), find: (c, d) => { const q = d.q.trim().replace(/\s+/g, ' '); if (q.length < 2) return T.toast('Gib mindestens zwei Zeichen ein.', 'bad'); go(c, FIND + q); },
      more: c => more(c, cur(c).slice(FIND.length)),
      again: c => { search(c, cur(c).slice(FIND.length)); c.render(); },
      hist: (c, d) => { c.s.pos = T.clamp(c.s.pos + +d.n, 0, c.s.hist.length - 1); show(c); },
      ext: (c, d) => T.openExternal(d.url),
      qr: (c, d) => c.sheet(T.host(d.url), () => html`<div class="qrwrap">${T.qr(d.url)}<p class="muted">Mit der Handykamera scannen, dann öffnet sich die Seite auf deinem echten Handy.</p></div>`),
      mail: () => T.shell.open('mail', { compose: { to: 'jobs@stadt.ls', subject: 'Bewerbung' } }),
    },
  });
})();
