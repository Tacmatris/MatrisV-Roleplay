/* Dateien: Links, Texte und Fotos. Per Ziehen oder Klick an Spieler, Mails und Fraktionsakten geben. */
(() => {
  const U = T.ui, D = T.data, FO = ['Alle', 'Dokumente', 'Verträge', 'Beweise'], IC = { pdf: ['file-pdf', '#c0392f'], image: ['image', '#2867a8'], text: ['file-text', '#59636e'], link: ['compass', '#0c6f86'] };
  const folder = c => U.field('Ordner', 'folder', { opts: FO.slice(1), value: c.s.folder });
  T.app({
    id: 'files', name: 'Dateien', icon: 'folder', tint: 'linear-gradient(#4fa3e3,#2069b3)', state: () => ({ folder: 'Alle', sel: '', q: '' }), param: (c, p) => c.set({ folder: 'Alle', q: '', ...p }),
    view: c => {
      const q = c.s.q.toLowerCase(), l = D.files.filter(f => (c.s.folder === 'Alle' || f.folder === c.s.folder) && (!q || f.name.toLowerCase().includes(q))), f = D.files.find(x => x.id === c.s.sel);
      return html`<div class="pane"><header class="nav"><h1>Dateien</h1><div class="acts">${U.btn('Dokument schreiben', { act: 'write' }, { icon: 'ui:pencil-simple' })}${U.btn('Link hinzufügen', { act: 'add' }, { icon: 'ui:link-simple' })}</div></header><div class="sub-nav">${U.seg('folder', FO.map(x => [x, x]), c.s.folder)}${U.search('q', c.s.q, 'Dateien suchen')}</div>
        <div class="body files ${f ? 'with-prev' : ''}" data-scroll="${c.s.folder}"><div class="fgrid">${l.length ? l.map(x => { const k = IC[x.kind] || IC.text; return html`<button class="file ${x === f ? 'on' : ''}" draggable="true" data-file="${x.id}" data-set="sel" data-val="${x.id}">${T.hasImage(x) ? html`<img src="${T.photoSrc(x)}" alt="" draggable="false">` : html`<i style="color:${k[1]}">${T.icon(k[0])}</i>`}<b>${x.name}</b><small>${x.size}, ${T.when(x.date)}</small></button>`; }) : U.empty('folder', q ? 'Nichts gefunden' : 'Ordner ist leer', q ? 'Keine Datei passt zur Suche.' : 'Schreib ein Dokument, füge einen Link hinzu oder sichere ein Foto.')}</div>
        <div class="fside"><div class="drops">${[['share', 'user', 'An Spieler senden'], ['mail', 'envelope-simple', 'Per Mail senden'], ['case', 'shield-check', 'In Fraktionsakte']].map(([k, i, t]) => html`<button class="drop" data-drop="${k}" data-act="drop" data-to="${k}">${T.icon(i)}<span>${t}</span></button>`)}</div>${f ? html`<div class="card prev"><h3>${f.name}${U.ibtn('ui:trash', 'Löschen', { act: 'del', id: f.id }, 'danger')}</h3>${T.hasImage(f) ? html`<img src="${T.photoSrc(f)}" alt="${f.name}">` : f.url ? html`<p class="text small muted">${f.url}</p>${U.btn('Im Tablet öffnen', { act: 'visit', url: f.url }, { icon: 'compass', kind: 'pri block' })}` : html`<div class="paper text">${f.text}</div>`}</div>` : html`<p class="muted small" style="padding:0 .3rem">Zieh eine Datei auf ein Ziel oder wähle sie aus und klicke das Ziel an.</p>`}</div></div></div>`;
    },
    after: c => {
      T.$$('[data-file]', c.root).forEach(e => { e.ondragstart = ev => { ev.dataTransfer.setData('text/plain', 'mvfile:' + e.dataset.file); c.dragging = e.dataset.file; }; e.ondragend = () => { c.dragging = null; }; });
      T.$$('[data-drop]', c.root).forEach(e => { e.ondragover = ev => { ev.preventDefault(); e.classList.add('over'); }; e.ondragleave = () => e.classList.remove('over'); e.ondrop = ev => { ev.preventDefault(); e.classList.remove('over'); if (c.dragging) { c.s.sel = c.dragging; c.def.actions.drop(c, { to: e.dataset.drop }); } }; });
    },
    actions: {
      drop: (c, d) => {
        const f = D.files.find(x => x.id === c.s.sel); if (!f) return T.toast('Wähle zuerst eine Datei aus.', 'bad'); c.render();
        if (d.to === 'mail') return T.shell.open('mail', { compose: { file: f.id, subject: f.name.replace(/\.\w+$/, '').replace(/_/g, ' ') } });
        if (d.to === 'share') return c.sheet(`${f.name} senden`, () => U.people({ act: 'send', file: f.id }));
        if (!T.allowed(T.apps.mdt)) return c.sheet('In Akte ablegen', () => U.empty('shield-check', 'Kein Zugriff', 'Akten sehen nur Polizei, Rettungsdienst und Werkstatt.'));
        T.finder(c, 'In Akte ablegen', { act: 'file', file: f.id });
      },
      send: async (c, d) => { if (await T.run('files:send', { file: d.file, target: +d.id }, 'Datei gesendet')) c.closeSheet(); },
      file: async (c, d) => { if (await T.run('files:attach', { file: d.file, person: d.id }, `In der Akte von ${d.name} abgelegt`)) c.closeSheet(); },
      del: async (c, d) => { if (await T.run('files:delete', { id: d.id }, 'Datei gelöscht')) { D.files = D.files.filter(x => x.id !== d.id); c.set({ sel: '' }); } },
      visit: (c, d) => T.shell.open('browser', { url: d.url }),
      add: c => c.sheet('Datei per Link', () => html`<form data-submit="saveLink">${U.field('Name', 'name', { req: true, max: 100 })}${U.field('Link', 'url', { req: true, ph: 'https://...', max: 400 })}${folder(c)}${U.btn('Hinzufügen', {}, { type: 'submit', kind: 'pri block' })}</form>`),
      saveLink: async (c, d) => { if (!/^https:\/\//.test(d.url)) return T.toast('Der Link muss mit https:// beginnen.', 'bad'); const r = await T.run('files:add', { name: d.name, url: d.url, folder: d.folder }, 'Datei hinzugefügt'); if (r) { c.closeSheet(); c.set({ folder: d.folder, sel: r.id }); } },
      write: c => c.sheet('Dokument schreiben', () => html`<form data-submit="saveText"><div class="fields">${U.field('Name', 'name', { req: true, max: 100, ph: 'Zum Beispiel: Mietvertrag' })}${folder(c)}</div>${U.field('Text', 'text', { area: true, req: true })}${U.btn('Speichern', {}, { type: 'submit', kind: 'pri block' })}</form>`, { wide: true }),
      saveText: async (c, d) => { const r = await T.run('files:write', { name: d.name, text: d.text, folder: d.folder }, 'Dokument gespeichert'); if (r) { c.closeSheet(); c.set({ folder: d.folder, sel: r.id }); } },
    },
  });
})();
