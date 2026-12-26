(() => {
  const U = T.ui, D = T.data, src = p => p.src || T.sceneImage(p.scene, p.t);
  T.photoSrc = src;
  T.app({
    id: 'photos', name: 'Fotos', icon: 'camera', tint: 'linear-gradient(#9b59b6,#5a2d7a)', state: () => ({ tab: 'lib', album: 'Alle', view: '' }),
    view: c => {
      const albums = ['Alle', ...new Set([...D.photos.map(p => p.album), ...(D.albums || [])])], l = D.photos.filter(p => c.s.album === 'Alle' || p.album === c.s.album), v = D.photos.find(p => p.id === c.s.view);
      if (c.s.tab === 'cam') return html`<div class="pane shoot">${T.mount('feed', 'finder', { scene: 'street', clean: true })}<div class="shoot-bar"><button class="lastimg" data-set="tab" data-val="lib" aria-label="Fotos öffnen">${D.photos[0] && html`<img src="${src(D.photos[0])}" alt="">`}</button><button class="shutter" data-act="shoot" aria-label="Foto aufnehmen"></button><button class="btn" data-set="tab" data-val="lib">Fertig</button></div></div>`;
      if (v) return html`<div class="pane"><header class="nav"><button class="back" style="display:flex" data-set="view" data-val="" aria-label="Zurück">${T.icon('ui:caret-left')}</button><h1>${v.name}</h1><div class="acts">${U.ibtn('ui:pencil-simple', 'Umbenennen und verschieben', { act: 'edit', id: v.id })}${U.ibtn('ui:share-network', 'In Dateien sichern', { act: 'tofile', id: v.id })}${U.ibtn('ui:trash', 'Löschen', { act: 'del', id: v.id }, 'danger')}</div></header><div class="body bigphoto"><img src="${src(v)}" alt="${v.name}"><p class="muted">${v.album}, ${T.date(v.date)} um ${T.time(v.date)}</p></div></div>`;
      return U.page({ title: 'Fotos', actions: U.btn('Kamera', { set: 'tab', val: 'cam' }, { kind: 'pri', icon: 'camera' }), sub: html`${U.seg('album', albums.map(a => [a, a]), c.s.album)}${U.ibtn('ui:plus', 'Neues Album', { act: 'album' })}`, scroll: c.s.album, body: l.length ? html`<div class="pgrid">${l.map(p => html`<button data-set="view" data-val="${p.id}"><img src="${src(p)}" alt="${p.name}"><span>${p.name}</span></button>`)}</div>` : U.empty('image', 'Album ist leer', 'Mach ein Foto oder verschiebe Bilder hierher.') });
    },
    actions: {
      shoot: async c => { const s = c.comps.get('feed:finder').inst.snapshot(); T.sound.shutter(); const fl = T.el('', 'div', 'flash'); c.el.append(fl); setTimeout(() => fl.remove(), 260); if ((await T.api('photos:shoot', {})).ok) { D.photos.unshift({ id: T.uid(), name: `Foto ${T.time(Date.now())}`, src: s, album: 'Privat', date: Date.now() }); c.render(); } },
      edit: (c, d) => { const p = D.photos.find(x => x.id === d.id); c.sheet('Foto bearbeiten', () => html`<form data-submit="save" data-id="${p.id}">${U.field('Name', 'name', { value: p.name, req: true })}${U.field('Album', 'album', { value: p.album, opts: [...new Set([...D.photos.map(x => x.album), ...(D.albums || [])])] })}${U.btn('Speichern', {}, { type: 'submit', kind: 'pri block' })}</form>`); },
      save: async (c, d) => { const p = D.photos.find(x => x.id === d.id); if (await T.run('photos:edit', d, 'Gespeichert')) { p.name = d.name; p.album = d.album; c.closeSheet(); c.render(); } },
      album: c => c.sheet('Neues Album', () => html`<form data-submit="addAlbum">${U.field('Name', 'name', { req: true, max: 30 })}${U.btn('Album anlegen', {}, { type: 'submit', kind: 'pri block' })}</form>`), addAlbum: (c, d) => { (D.albums = D.albums || []).push(d.name); c.closeSheet(); c.set({ album: d.name }); },
      tofile: (c, d) => { const p = D.photos.find(x => x.id === d.id); D.files.unshift({ id: T.uid(), name: p.name, kind: 'image', size: '1,2 MB', folder: 'Beweise', date: Date.now(), scene: p.scene, t: p.t, src: p.src }); T.toast('In Dateien gesichert, Ordner Beweise'); },
      del: async (c, d) => { if (await T.run('photos:delete', { id: d.id }, 'Foto gelöscht')) { D.photos = D.photos.filter(x => x.id !== d.id); c.set({ view: '' }); } },
    },
  });
})();
