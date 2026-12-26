(() => {
  const U = T.ui, D = T.data, list = () => D.cameras.filter(k => !k.jobs || k.jobs.includes(D.profile.job.name));
  T.app({
    id: 'cameras', name: 'Kameras', icon: 'security-camera', tint: 'linear-gradient(#56616c,#20272e)', state: () => ({ sel: '', grid: false }),
    view: c => {
      const l = list(), k = l.find(x => x.id === c.s.sel) || l[0], groups = [...new Set(l.map(x => x.group))];
      return U.split({ title: 'Kameras', sideActions: U.ibtn(c.s.grid ? 'ui:corners-out' : 'ui:squares-four', c.s.grid ? 'Einzelbild' : 'Alle Kameras zeigen', { act: 'grid' }), side: groups.map(g => U.group(g, l.filter(x => x.group === g).map(x => U.row({ icon: x.group === 'Drohnen' ? 'drone' : 'security-camera', tint: x.group === 'Drohnen' ? '#5a57b0' : '#59636e', title: x.name, sub: x.info, sel: x === k && !c.s.grid, data: { act: 'pick', id: x.id } })))), mainTitle: c.s.grid ? 'Alle Kameras' : k.name, open: !!c.s.sel || c.s.grid, back: 'sel',
        mainActions: !c.s.grid && html`${U.ibtn('ui:caret-left', 'Vorige Kamera', { act: 'step', n: -1 })}${U.ibtn('ui:caret-right', 'Nächste Kamera', { act: 'step', n: 1 })}`,
        main: c.s.grid ? html`<div class="camgrid">${l.map(x => html`<button data-act="pick" data-id="${x.id}" aria-label="${x.name}">${T.mount('feed', 'g' + x.id, { scene: x.scene, name: x.name, info: '', small: true })}</button>`)}</div>`
          : html`${T.mount('feed', 'main', { scene: k.scene, name: k.name, info: k.info })}<div class="btns" style="margin:1.1rem 0 1.4rem">${U.btn('Foto speichern', { act: 'snap', id: k.id }, { kind: 'pri', icon: 'camera' })}${U.btn('Auf Karte zeigen', { act: 'map', id: k.id }, { icon: 'map-pin' })}${U.btn('Fotos öffnen', { act: '$open', app: 'photos' }, { icon: 'image' })}</div>${U.group('Details', html`${U.row({ title: 'Standort', val: T.area(k.x, k.y) })}${U.row({ title: 'Typ', val: k.group === 'Drohnen' ? 'Drohne' : 'Feste Kamera' })}${U.row({ title: 'Status', val: U.chip('Online', 'good', 'wifi-high') })}`)}` });
    },
    actions: {
      grid: c => c.set({ grid: !c.s.grid, sel: '' }), pick: (c, d) => c.set({ sel: d.id, grid: false }), step: (c, d) => { const l = list(), i = l.findIndex(x => x.id === (c.s.sel || l[0].id)); c.set({ sel: l[(i + +d.n + l.length) % l.length].id }); },
      snap: async (c, d) => { const k = D.cameras.find(x => x.id === d.id), f = c.comps.get('feed:main').inst, src = f.snapshot(); T.sound.shutter(); if (await T.run('photos:save', { name: k.name, camera: k.id }, 'In Fotos gespeichert, Album Beweise')) D.photos.unshift({ id: T.uid(), name: k.name, src, album: 'Beweise', date: Date.now() }); },
      map: (c, d) => { const k = D.cameras.find(x => x.id === d.id); T.waypoint(k.x, k.y, k.name); },
    },
  });
})();
