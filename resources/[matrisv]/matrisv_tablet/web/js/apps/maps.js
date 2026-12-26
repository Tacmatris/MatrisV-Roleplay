(() => {
  const U = T.ui, D = T.data;
  T.places = { shop: ['Läden', 'shopping-cart', '#2f7a45'], garage: ['Garagen', 'garage', '#2867a8'], job: ['Jobs und Behörden', 'briefcase', '#5a57b0'], bank: ['Banken', 'bank', '#8a6410'], fuel: ['Tanken und Laden', 'gas-pump', '#b34f14'], event: ['Events', 'star', '#b0306f'] };
  T.app({
    id: 'maps', name: 'Karte', icon: 'map-trifold', tint: 'linear-gradient(#54a86b,#2b7da6)', local: true, live: ['waypoint'], state: () => ({ off: [], q: '', sel: '', tap: null }),
    param: (c, p) => c.set(p),
    view: c => {
      const s = c.s, q = s.q.toLowerCase(), list = D.places.filter(p => !s.off.includes(p.cat) && (!q || p.name.toLowerCase().includes(q))).map(p => ({ ...p, d: T.dist(D.me, [p.x, p.y]) })).sort((a, b) => a.d - b.d), sel = D.places.find(p => p.id === s.sel), w = D.waypoint;
      const pins = list.map(p => ({ id: p.id, x: p.x, y: p.y, icon: T.places[p.cat][1], color: T.places[p.cat][2], label: p.name, sel: p.id === s.sel })); if (w) pins.push({ id: 'way', x: w.x, y: w.y, icon: 'flag', color: '#8a2be2', label: w.label, sel: true });
      return U.split({ title: 'Karte', sideSub: html`${U.search('q', s.q, 'Ort suchen')}<div class="filters">${Object.entries(T.places).map(([k, p]) => html`<button class="${s.off.includes(k) ? '' : 'on'}" style="--c:${p[2]}" data-act="cat" data-cat="${k}" title="${p[0]}" aria-label="${p[0]}" aria-pressed="${s.off.includes(k) ? 'false' : 'true'}">${T.icon(p[1])}</button>`)}</div>`,
        side: list.length ? html`<div class="list">${list.map(p => U.row({ icon: T.places[p.cat][1], tint: T.places[p.cat][2], title: p.name, sub: `${T.area(p.x, p.y)}, ${T.km(p.d)}`, sel: p.id === s.sel, data: { act: 'sel', id: p.id } }))}</div>` : U.empty('map-pin', 'Nichts gefunden', 'Prüfe die Schreibweise oder schalte mehr Kategorien ein.'),
        main: html`${T.mount('map', 'main', { pins, zoom: 4, onPin: id => id !== 'way' && c.set({ sel: id, tap: null }), onTap: (x, y) => c.set({ tap: [x, y], sel: '' }), focus: s.sel, focusAt: sel && [sel.x, sel.y] })}${(sel || s.tap || w) && html`<div class="map-card glass">${sel ? html`<div><b>${sel.name}</b><small>${T.places[sel.cat][0]}, ${T.km(T.dist(D.me, [sel.x, sel.y]))} entfernt</small></div>${U.btn('Route', { act: 'route' }, { kind: 'pri', icon: 'ui:navigation-arrow' })}` : s.tap ? html`<div><b>${T.area(...s.tap)}</b><small>Position ${s.tap[0]}, ${s.tap[1]}</small></div>${U.btn('Wegpunkt setzen', { act: 'route' }, { kind: 'pri', icon: 'map-pin' })}` : html`<div><b>${w.label}</b><small>${T.km(T.dist(D.me, [w.x, w.y]))}, etwa ${Math.max(1, Math.round(T.dist(D.me, [w.x, w.y]) / 1100))} Min.</small></div>${U.btn('Beenden', { act: 'stop' })}`}</div>`}`,
        mainTitle: '', open: !!s.sel || !!s.tap, flush: true, stack: true });
    },
    actions: { cat: (c, d) => c.set({ off: c.s.off.includes(d.cat) ? c.s.off.filter(x => x !== d.cat) : [...c.s.off, d.cat] }), sel: (c, d) => c.set({ sel: d.id, tap: null }), route: c => { const p = D.places.find(x => x.id === c.s.sel), t = c.s.tap; c.s.sel = ''; c.s.tap = null; T.waypoint(...(p ? [p.x, p.y, p.name] : [...t, T.area(...t)])); }, stop: c => { D.waypoint = null; T.client('waypoint', { clear: true }); c.render(); } },
  });
})();
