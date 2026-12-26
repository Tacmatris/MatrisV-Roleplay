(() => {
  const U = T.ui, D = T.data, TY = { tow: ['Abschlepper', 'truck', '#a9730f'], medic: ['Medic', 'first-aid-kit', '#c62832'], mechanic: ['Mechaniker', 'wrench', '#2867a8'] };
  const eta = u => Math.max(1, Math.round(1 + T.dist(D.me, [u.x, u.y]) / 380));
  // Anfahrt im Prototyp: Fahrzeug nähert sich Schritt für Schritt
  const step = () => { const j = D.rescue.job; if (!j || !j.unit || j.done) return; const u = j.unit, d = T.dist(D.me, [u.x, u.y]); if (d < 60) { j.done = true; T.island.activity('rescue', null); T.notify({ app: 'rescue', icon: 'check-circle', color: '#13803f', title: `${u.name} ist da`, text: `${TY[u.type][0]} von ${u.firm}` }); } else { const k = Math.min(1, 34 / d); u.x += (D.me[0] - u.x) * k; u.y += (D.me[1] - u.y) * k; j.path = [[u.x, u.y], D.me]; } T.emit('rescue'); };
  setInterval(() => !T.inGame && step(), 1000);
  T.app({
    id: 'rescue', name: 'Pannenhilfe', icon: 'first-aid-kit', tint: 'linear-gradient(#e25353,#a32430)', live: ['rescue'], state: () => ({ type: 'all', sel: '' }),
    view: c => {
      const j = D.rescue.job, un = D.rescue.units.filter(u => c.s.type === 'all' || u.type === c.s.type).sort((a, b) => eta(a) - eta(b));
      return html`<div class="pane"><header class="nav"><h1>Pannenhilfe</h1></header>${!j && html`<div class="sub-nav">${U.seg('type', [['all', 'Alle'], ...Object.entries(TY).map(([k, v]) => [k, v[0]])], c.s.type)}</div>`}<div class="find" style="flex:1">${T.mount('map', 'm', { zoom: 5, pins: (j?.unit ? [j.unit] : un).map(u => ({ id: u.id, x: u.x, y: u.y, icon: TY[u.type][1], color: TY[u.type][2], label: u.name, sel: u.id === c.s.sel || !!j })), path: j?.path, onPin: id => c.set({ sel: id }) })}
        <div class="find-card glass">${j ? html`<div class="find-act"><h3>${j.done ? 'Hilfe ist da' : j.unit ? `${j.unit.name} ist unterwegs` : 'Suche freie Helfer'}</h3>${j.unit ? html`<p class="muted">${TY[j.unit.type][0]}, ${j.unit.firm}</p>${!j.done && html`<p class="etabig">${eta(j.unit)} Min.</p><p class="muted small">${T.km(T.dist(D.me, [j.unit.x, j.unit.y]))} entfernt</p>`}` : html`<p class="muted">Dein Auftrag ist raus. Der Erste, der annimmt, fährt los.</p>`}<div class="btns" style="margin-top:1rem">${j.done ? U.btn('Auftrag abschließen', { act: 'end' }, { kind: 'pri' }) : U.btn('Auftrag abbrechen', { act: 'end' }, { kind: 'danger' })}</div></div>`
          : html`<div class="list" style="background:none">${un.length ? un.map(u => U.row({ icon: TY[u.type][1], tint: TY[u.type][2], title: u.name, sub: `${u.firm}, ${String(u.rating).replace('.', ',')} Sterne`, val: `${eta(u)} Min.`, strong: true, sel: u.id === c.s.sel, data: { set: 'sel', val: u.id } })) : U.empty('truck', 'Niemand im Dienst', 'Versuch es später oder wähle eine andere Kategorie.')}</div><div class="find-act">${U.btn(c.s.sel ? 'Hilfe anfordern' : 'Schnellste Hilfe anfordern', { act: 'call' }, { kind: 'pri block', dis: !un.length })}</div>`}</div></div></div>`;
    },
    actions: {
      call: async c => { const un = D.rescue.units.filter(u => c.s.type === 'all' || u.type === c.s.type).sort((a, b) => eta(a) - eta(b)), u = D.rescue.units.find(x => x.id === c.s.sel) || un[0]; if (!await T.run('rescue:request', { unit: u.id, type: u.type })) return; const j = D.rescue.job = {}; c.render(); setTimeout(() => { if (D.rescue.job !== j) return; j.unit = { ...u }; j.path = [[u.x, u.y], D.me]; T.notify({ app: 'rescue', icon: TY[u.type][1], color: TY[u.type][2], title: `${u.name} hat angenommen`, text: `Ankunft in etwa ${eta(u)} Minuten` }); T.island.activity('rescue', { icon: TY[u.type][1], color: '#ffb547', left: u.name.split(' ').pop(), right: () => `${eta(j.unit)} Min.`, app: 'rescue' }); T.emit('rescue'); }, 2200); },
      end: async c => { await T.api('rescue:end', {}); D.rescue.job = null; T.island.activity('rescue', null); c.render(); },
    },
  });
})();
