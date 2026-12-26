/* Überwachungskameras und Drohnen. Im Spiel läuft immer nur ein Bild, weil es das echte Spielbild ist. */
(() => {
  const U = T.ui, D = T.data, isDrone = k => k.drone || k.group === 'Drohnen';
  const cam = k => k.drone ? { drone: true } : { x: k.x, y: k.y, z: k.z, rx: k.rx, rz: k.rz, fov: k.fov };
  const FLY = [['f', 1, 'ui:arrow-up', 'Vorwärts'], ['r', -1, 'ui:arrow-left', 'Links'], ['f', -1, 'ui:arrow-down', 'Zurück'], ['r', 1, 'ui:arrow-right', 'Rechts'], ['u', 1, 'ui:caret-up', 'Steigen'], ['u', -1, 'ui:caret-down', 'Sinken']];
  T.app({
    id: 'cameras', name: 'Kameras', icon: 'security-camera', tint: 'linear-gradient(#56616c,#20272e)', state: () => ({ sel: '', grid: false }), param: (c, p) => c.set(p),
    view: c => {
      const l = D.cameras, k = l.find(x => x.id === c.s.sel) || l[0], groups = [...new Set(l.map(x => x.group))], grid = c.s.grid && !T.inGame, add = U.ibtn('ui:plus', 'Eigene Kamera anbringen', { act: 'add' });
      if (!k) return U.page({ title: 'Kameras', body: U.empty('security-camera', 'Keine Kameras', 'Bring eine eigene Kamera an, zum Beispiel an deinem Haus.', U.btn('Kamera anbringen', { act: 'add' }, { kind: 'pri' })) });
      return U.split({ title: 'Kameras', sideActions: html`${!T.inGame && U.ibtn(grid ? 'ui:corners-out' : 'ui:squares-four', grid ? 'Einzelbild' : 'Alle Kameras zeigen', { act: 'grid' })}${add}`, side: groups.map(g => U.group(g, l.filter(x => x.group === g).map(x => U.row({ icon: isDrone(x) ? 'drone' : 'security-camera', tint: isDrone(x) ? '#5a57b0' : '#59636e', title: x.name, sub: x.info, sel: x === k && !grid, data: { act: 'pick', id: x.id } })))), mainTitle: grid ? 'Alle Kameras' : k.name, open: !!c.s.sel || grid, back: 'sel',
        mainActions: !grid && l.length > 1 && html`${U.ibtn('ui:caret-left', 'Vorige Kamera', { act: 'step', n: -1 })}${U.ibtn('ui:caret-right', 'Nächste Kamera', { act: 'step', n: 1 })}`,
        main: grid ? html`<div class="camgrid">${l.map(x => html`<button data-act="pick" data-id="${x.id}" aria-label="${x.name}">${T.mount('feed', 'g' + x.id, { scene: x.scene || 'street', name: x.name, info: '', small: true })}</button>`)}</div>`
          : html`${T.mount('feed', 'main', { scene: k.scene || 'street', name: k.name, info: k.info || '', cam: cam(k) })}${T.inGame && html`<p class="muted small" style="margin-top:.7rem">Ziehen schwenkt, das Mausrad zoomt.</p>`}
            <div class="btns" style="margin:1.1rem 0 1.4rem">${U.btn('Foto speichern', { act: 'snap', id: k.id }, { kind: 'pri', icon: 'camera', dis: c.busy })}${k.x != null && U.btn('Auf Karte zeigen', { act: 'map', id: k.id }, { icon: 'map-pin' })}${U.btn('Fotos öffnen', { act: '$open', app: 'photos' }, { icon: 'image' })}</div>
            ${k.drone && T.inGame && html`<div class="fly">${FLY.map(([a, v, i, t]) => html`<button class="btn icon" data-fly="${a}" data-v="${v}" aria-label="${t}" title="${t}">${T.icon(i)}</button>`)}<span class="muted small">Gedrückt halten zum Fliegen. Reichweite 300 m.</span></div>`}
            ${U.group('Details', html`${k.x != null && U.row({ title: 'Standort', val: T.area(k.x, k.y) })}${U.row({ title: 'Typ', val: isDrone(k) ? 'Drohne' : k.group === 'Meine Kameras' || k.group === 'Fraktion' ? 'Eigene Kamera' : 'Feste Kamera' })}${k.mine && U.row({ title: html`<span class="bad">Kamera abnehmen</span>`, data: { act: 'remove', id: k.id } })}`)}` });
    },
    after: c => T.$$('[data-fly]', c.root).forEach(b => { b.onpointerdown = () => { T.client('camMove', { [b.dataset.fly]: +b.dataset.v }); const up = () => { T.client('camMove', {}); removeEventListener('pointerup', up); removeEventListener('pointercancel', up); }; addEventListener('pointerup', up); addEventListener('pointercancel', up); }; }),
    actions: {
      grid: c => c.set({ grid: !c.s.grid, sel: '' }), pick: (c, d) => c.set({ sel: d.id, grid: false }), step: (c, d) => { const l = D.cameras, i = l.findIndex(x => x.id === (c.s.sel || l[0].id)); c.set({ sel: l[(i + +d.n + l.length) % l.length].id }); },
      snap: async (c, d) => { const k = D.cameras.find(x => x.id === d.id), src = c.comps.get('feed:main').inst.snapshot(); T.sound.shutter(); c.busy = true; c.render(); if (await T.savePhoto(src, k.name, 'Beweise')) T.toast('In Fotos gespeichert, Album Beweise'); c.busy = false; c.render(); },
      map: (c, d) => { const k = D.cameras.find(x => x.id === d.id); T.waypoint(k.x, k.y, k.name); },
      add: c => c.sheet('Eigene Kamera', () => html`<form data-submit="save"><p class="muted" style="margin-bottom:1rem">Die Kamera hängt dort, wo du gerade stehst, etwas über Kopfhöhe, und schaut in deine Blickrichtung.</p>${U.field('Name', 'name', { req: true, max: 40, ph: 'Zum Beispiel: Einfahrt' })}${D.profile.job.boss && html`<div class="list" style="margin-bottom:1rem">${U.check(`Für alle bei ${D.profile.job.label}`, 'team', 'Das ganze Team sieht das Bild.')}</div>`}${U.btn('Kamera anbringen', {}, { type: 'submit', kind: 'pri block' })}</form>`),
      save: async (c, d) => { if (await T.run('cameras:add', { name: d.name, team: !!d.team }, 'Kamera angebracht')) { c.closeSheet(); c.set({ sel: D.cameras[D.cameras.length - 1]?.id || '' }); } },
      remove: async (c, d) => { if (await T.run('cameras:remove', { id: d.id }, 'Kamera abgenommen')) c.set({ sel: '' }); },
    },
  });
})();
