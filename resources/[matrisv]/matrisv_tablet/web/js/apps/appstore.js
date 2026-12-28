(() => {
  const U = T.ui, D = T.data, FIX = ['settings', 'appstore', 'profile', 'maps', 'mdt'];
  const TXT = { billing: 'Rechnungen bezahlen und schreiben', files: 'Dokumente, Verträge und Beweise', photos: 'Fotos aufnehmen und in Alben ordnen', calendar: 'Termine und Einsatzpläne mit Erinnerung', mail: 'Post für deinen Charakter', cars: 'Fahrzeuge orten, abschließen und prüfen', notes: 'Notizen und Checklisten', business: 'Personal, Kasse und Protokoll deiner Firma', stocks: 'Aktien und Coins handeln, Preisalarme setzen', finance: 'Einkommen, Steuern und Kredite im Blick', checkin: 'Webseiten der Fraktionen und Tickets als QR-Code', events: 'Events ankündigen und finden', bank: 'Geld überweisen, auch an Leute, die nicht da sind', chat: 'Nachrichten an Personen und dein Team', ads: 'Kleinanzeigen und Stellenangebote', clock: 'Wecker, Stoppuhr und Timer', calc: 'Rechnen mit Verlauf', game: 'Zahlen schieben bis zur 2048, mit Bestenliste', logistics: 'Lagerbestand prüfen, Ware bestellen und entnehmen', news: 'Nachrichten aus Los Santos', browser: 'Browser mit der Suchmaschine Matrose', rescue: 'Abschlepper, Medics und Mechaniker rufen, Notruf absetzen', cameras: 'Überwachungskameras und Drohnen', traffic: 'Blitzer, Maut und Staus', weather: 'Vorhersage, Radar und Events' };
  T.app({
    id: 'appstore', name: 'App Store', icon: 'storefront', tint: 'linear-gradient(#37a0dd,#1a62b5)', local: true, live: ['settings'], state: () => ({ tab: 'all', q: '' }),
    view: c => {
      const q = c.s.q.toLowerCase(), all = Object.values(T.apps).filter(a => !a.secret && T.allowed(a) && !a.external), ext = [...D.store, ...Object.values(T.apps).filter(a => a.external && !D.store.some(s => s.id === a.id))], f = a => !q || a.name.toLowerCase().includes(q);
      const item = (a, on, fixed) => html`<div class="store-item"><span style="font-size:3.7rem">${U.appIcon(a)}</span><div><b>${a.name}</b><small>${a.text || TXT[a.id] || 'Gehört zur Grundausstattung'}</small></div>${fixed ? U.btn('Öffnen', { act: '$open', app: a.id }) : on ? html`<div class="btns">${U.btn('Öffnen', { act: '$open', app: a.id })}${U.ibtn('ui:trash', a.name + ' entfernen', { act: 'rm', id: a.id }, 'danger')}</div>` : U.btn('Laden', { act: 'get', id: a.id }, { kind: 'pri' })}</div>`;
      const opt = all.filter(a => !FIX.includes(a.id) && f(a));
      return U.page({ title: 'App Store', actions: U.btn('Code einlösen', { act: 'code' }, { icon: 'ticket' }), sub: html`${U.seg('tab', [['all', 'Apps'], ['ext', 'Script-Hub']], c.s.tab)}${U.search('q', c.s.q, 'Apps suchen')}`, scroll: c.s.tab,
        body: c.s.tab === 'all' ? html`<div class="store">${opt.sort((a, b) => T.installed(a) - T.installed(b) || a.name.localeCompare(b.name)).map(a => item(a, T.installed(a)))}</div>` : (ext.length ? html`<div class="store">${ext.filter(f).map(a => item(a, T.settings.extra.includes(a.id)))}</div>` : U.empty('puzzle-piece', 'Noch keine Erweiterungen', 'Andere Scripts auf dem Server können hier eigene Apps anbieten.')) });
    },
    actions: {
      get: (c, d) => { const s = D.store.find(x => x.id === d.id); if (s) T.registerApp(s); T.set({ removed: T.settings.removed.filter(x => x !== d.id), extra: s || T.apps[d.id]?.external ? [...new Set([...T.settings.extra, d.id])] : T.settings.extra }); T.toast(`${T.apps[d.id].name} ist installiert`); },
      rm: (c, d) => { T.set(T.apps[d.id].external ? { extra: T.settings.extra.filter(x => x !== d.id) } : { removed: [...T.settings.removed, d.id] }); T.toast(`${T.apps[d.id].name} entfernt`); },
      code: c => c.sheet('Code einlösen', () => html`<form data-submit="redeem">${U.field('Einladungscode', 'code', { req: true })}${U.btn('Einlösen', {}, { type: 'submit', kind: 'pri block' })}</form>`),
      redeem: async (c, d) => { const r = await T.run('store:redeem', { code: d.code }); if (!r) return; T.set({ extra: [...new Set([...T.settings.extra, r.app])] }); c.closeSheet(); T.toast('Eine neue App liegt auf deinem Homescreen'); },
    },
  });
  // Externe Resource als App: läuft in einem eigenen iframe
  T.registerApp = a => T.app({ id: a.id, name: a.name, icon: T.iconPaths[a.icon] ? a.icon : 'puzzle-piece', img: a.img, tint: a.tint || '#4d5660', text: a.text, external: true, secret: true, local: true, hold: () => true, view: () => U.page({ title: a.name, flush: true, body: T.mount('frame', a.id, { url: a.url, name: a.name, app: a.id }, 'frame') }) });
  T.mounts.frame = (el, o) => { el.innerHTML = html`<iframe src="${T.safeUrl(o.url)}" title="${o.name}" sandbox="allow-scripts allow-same-origin allow-forms"></iframe>`; const f = el.firstChild; f._app = o.app;
    // Tastatur zurückholen, sobald die Maus die Seite verlässt, sonst reagiert Esc nicht mehr
    f.onmouseleave = () => { if (document.activeElement === f) { f.blur(); window.focus(); } }; return { update() {}, destroy() {} }; };
})();
