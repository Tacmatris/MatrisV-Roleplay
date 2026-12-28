/* Kamera und Fotos. Im Spiel zeigt der Sucher das echte Spielbild, client/camera.lua hält die Kamera. */
(() => {
  const U = T.ui, D = T.data, find = id => D.photos.find(p => p.id === id);
  const albums = c => [...new Set(['Privat', ...D.photos.map(p => p.album), ...(c.s.albums || [])])];
  // Auswahl eines Fotos in Formularen anderer Apps
  T.photoField = () => U.field('Foto', 'photo', { opts: [['', 'Kein Foto'], ...D.photos.map(p => [p.id, p.name])] });
  T.savePhoto = async (src, name, album) => { const img = await T.upload(src); return img ? T.run('photos:save', { img, name, album }) : null; };
  T.app({
    id: 'photos', name: 'Fotos', icon: 'camera', tint: 'linear-gradient(#9b59b6,#5a2d7a)', state: () => ({ tab: 'lib', album: 'Alle', view: '', albums: [] }), param: (c, p) => c.set({ tab: 'lib', view: '', ...p }),
    view: c => {
      const l = D.photos.filter(p => c.s.album === 'Alle' || p.album === c.s.album), v = find(c.s.view);
      if (c.s.tab === 'cam') return html`<div class="pane shoot">${T.mount('feed', 'finder', { scene: 'street', clean: true, cam: { photo: true, selfie: !!c.s.selfie } })}<div class="shoot-bar"><button class="lastimg" data-set="tab" data-val="lib" aria-label="Fotos öffnen">${D.photos[0] && html`<img src="${T.photoSrc(D.photos[0])}" alt="">`}</button><button class="shutter ${c.busy ? 'busy' : ''}" data-act="shoot" aria-label="Foto aufnehmen"></button><div class="btns" style="flex-direction:column">${U.ibtn('ui:camera-rotate', c.s.selfie ? 'Nach vorn fotografieren' : 'Selfie', { act: 'flip' })}<button class="btn" data-set="tab" data-val="lib">Fertig</button></div></div></div>`;
      if (v) return html`<div class="pane"><header class="nav"><button class="back" style="display:flex" data-set="view" data-val="" aria-label="Zurück">${T.icon('ui:caret-left')}</button><h1>${v.name}</h1><div class="acts">${U.ibtn('ui:pencil-simple', 'Umbenennen und verschieben', { act: 'edit', id: v.id })}${U.ibtn('ui:share-network', 'In Dateien sichern', { act: 'tofile', id: v.id })}${U.ibtn('ui:trash', 'Löschen', { act: 'del', id: v.id }, 'danger')}</div></header><div class="body bigphoto"><img src="${T.photoSrc(v)}" alt="${v.name}"><p class="muted">${v.album}, ${T.date(v.date)} um ${T.time(v.date)}</p></div></div>`;
      return U.page({ title: 'Fotos', actions: U.btn('Kamera', { set: 'tab', val: 'cam' }, { kind: 'pri', icon: 'camera' }), sub: html`${U.seg('album', ['Alle', ...albums(c)].map(a => [a, a]), c.s.album)}${U.ibtn('ui:plus', 'Neues Album', { act: 'album' })}`, scroll: c.s.album, body: l.length ? html`<div class="pgrid">${l.map(p => html`<button data-set="view" data-val="${p.id}"><img src="${T.photoSrc(p)}" alt="${p.name}"><span>${p.name}</span></button>`)}</div>` : U.empty('image', c.s.album === 'Alle' ? 'Noch keine Fotos' : 'Album ist leer', 'Mach ein Foto oder verschiebe Bilder hierher.') });
    },
    actions: {
      flip: c => c.set({ selfie: !c.s.selfie }),
      shoot: async c => { if (c.busy) return; const s = c.comps.get('feed:finder').inst.snapshot(); T.sound.shutter(); const fl = T.el('', 'div', 'flash'); c.el.append(fl); setTimeout(() => fl.remove(), 260); c.busy = true; c.render(); await T.savePhoto(s, `Foto ${T.time(Date.now())}`, 'Privat'); c.busy = false; c.render(); },
      edit: (c, d) => { const p = find(d.id); c.sheet('Foto bearbeiten', () => html`<form data-submit="save" data-id="${p.id}">${U.field('Name', 'name', { value: p.name, req: true, max: 80 })}${U.field('Album', 'album', { value: p.album, opts: albums(c) })}${U.btn('Speichern', {}, { type: 'submit', kind: 'pri block' })}</form>`); },
      save: async (c, d) => { if (await T.run('photos:edit', { id: d.id, name: d.name, album: d.album }, 'Gespeichert')) { Object.assign(find(d.id), { name: d.name, album: d.album }); c.closeSheet(); c.render(); } },
      album: c => c.sheet('Neues Album', () => html`<form data-submit="addAlbum">${U.field('Name', 'name', { req: true, max: 30 })}${U.btn('Album anlegen', {}, { type: 'submit', kind: 'pri block' })}</form>`), addAlbum: (c, d) => { c.s.albums.push(d.name.trim()); c.closeSheet(); c.set({ album: d.name.trim() }); },
      tofile: (c, d) => T.run('files:photo', { id: d.id }, 'In Dateien gesichert, Ordner Beweise'),
      del: async (c, d) => { if (await T.run('photos:delete', { id: d.id }, 'Foto gelöscht')) { D.photos = D.photos.filter(x => x.id !== d.id); c.set({ view: '' }); } },
    },
  });
})();
