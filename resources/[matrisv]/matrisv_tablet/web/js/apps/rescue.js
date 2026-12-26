/* Pannenhilfe und Notruf: zeigt Helfer im Dienst und verfolgt die Anfahrt live */
(() => {
  const U = T.ui, D = T.data, TY = { tow: ['Abschlepper', 'truck', '#a9730f'], medic: ['Rettungsdienst', 'first-aid-kit', '#c62832'], mechanic: ['Mechaniker', 'wrench', '#2867a8'], police: ['Polizei', 'police-car', '#33408f'] };
  const eta = u => Math.max(1, Math.round(T.dist(D.me, [u.x, u.y]) / 1000)), near = l => [...l].sort((a, b) => eta(a) - eta(b)), place = () => D.world.street || T.area(...D.me);
  // Die Dynamic Island zeigt die Anfahrt, auch wenn die App zu ist
  let shown = false; const isl = () => { const j = D.rescue.job, on = !!(j?.unit && !j.done); if (on === shown) return; shown = on; T.island.activity('rescue', on ? { icon: TY[j.type]?.[1] || 'truck', color: '#ffb547', left: j.unit.name.split(' ').pop(), right: () => D.rescue.job?.unit ? `${eta(D.rescue.job.unit)} Min.` : '', app: 'rescue' } : null); };
  T.on('data', isl); T.on('rescue', isl);
  T.app({
    id: 'rescue', name: 'Pannenhilfe', icon: 'first-aid-kit', tint: 'linear-gradient(#e25353,#a32430)', live: ['rescue'], state: () => ({ type: 'all', sel: '' }),
    view: c => {
      const j = D.rescue.job, un = near(D.rescue.units.filter(u => c.s.type === 'all' || u.type === c.s.type)), jt = j && TY[j.type];
      return html`<div class="pane"><header class="nav"><h1>Pannenhilfe</h1><div class="acts">${U.btn('Notruf', { act: 'sos' }, { icon: 'siren', kind: 'danger' })}</div></header>${!j && html`<div class="sub-nav">${U.seg('type', [['all', 'Alle'], ['mechanic', 'Mechaniker'], ['medic', 'Rettungsdienst']], c.s.type)}</div>`}<div class="find" style="flex:1">${T.mount('map', 'm', { zoom: 5, pins: (j ? [j.unit].filter(Boolean) : un).map(u => ({ id: u.id || 'u', x: u.x, y: u.y, icon: TY[u.type]?.[1] || 'truck', color: TY[u.type]?.[2], label: u.name, sel: u.id === c.s.sel || !!j })), path: j?.unit && !j.done ? [[j.unit.x, j.unit.y], D.me] : null, onPin: id => c.set({ sel: id }) })}
        <div class="find-card glass">${j ? html`<div class="find-act"><h3>${j.done ? 'Hilfe ist da' : j.unit ? `${j.unit.name} ist unterwegs` : 'Anfrage ist raus'}</h3>${j.unit ? html`<p class="muted">${jt?.[0]}, ${j.unit.firm}</p>${!j.done && html`<p class="etabig">${eta(j.unit)} Min.</p><p class="muted small">${T.km(T.dist(D.me, [j.unit.x, j.unit.y]))} entfernt</p>`}` : html`<p class="muted">${jt?.[0]} angefragt. Wer zuerst annimmt, fährt los.</p>`}<div class="btns" style="margin-top:1rem">${j.done ? U.btn('Auftrag abschließen', { act: 'end' }, { kind: 'pri' }) : U.btn('Auftrag abbrechen', { act: 'end' }, { kind: 'danger' })}</div></div>`
          : html`<div class="list" style="background:none">${un.length ? un.map(u => U.row({ icon: TY[u.type][1], tint: TY[u.type][2], title: u.name, sub: u.firm, val: `${eta(u)} Min.`, strong: true, sel: u.id === c.s.sel, data: { set: 'sel', val: u.id } })) : U.empty('truck', 'Niemand im Dienst', 'Versuch es später oder wähle eine andere Kategorie.')}</div><div class="find-act">${U.btn('Hilfe anfordern', { act: 'call' }, { kind: 'pri block', dis: !un.length })}</div>`}</div></div></div>`;
    },
    actions: {
      call: c => { const u = D.rescue.units.find(x => x.id === c.s.sel), have = k => D.rescue.units.some(x => x.type === k), opts = [have('mechanic') && ['mechanic', 'Mechaniker, Reparatur vor Ort'], have('mechanic') && ['tow', 'Abschlepper'], have('medic') && ['medic', 'Rettungsdienst']].filter(Boolean); c.sheet('Hilfe anfordern', () => html`<form data-submit="request">${U.field('Wer soll kommen?', 'type', { opts, value: u?.type || c.s.type })}${U.field('Was ist passiert?', 'text', { area: true, ph: 'Zum Beispiel: Motor springt nicht an' })}<p class="muted small" style="margin-bottom:1rem">Dein Standort wird mitgeschickt: ${place()}.</p>${U.btn('Anfordern', {}, { type: 'submit', kind: 'pri block' })}</form>`); },
      request: async (c, d) => { if (await T.run('rescue:request', { type: d.type, text: d.text, place: place() }, 'Anfrage gesendet')) c.closeSheet(); },
      end: async c => { await T.run('rescue:end', {}); c.render(); },
      sos: c => c.sheet('Notruf', () => html`<form data-submit="sendSos">${U.field('An', 'job', { opts: [['police', 'Polizei'], ['ambulance', 'Rettungsdienst']] })}${U.field('Was ist passiert?', 'text', { area: true, req: true })}<div class="list" style="margin-bottom:1rem">${U.check('Anonym melden', 'anonymous', 'Dein Name und deine Nummer bleiben verborgen, dein Standort nicht.')}</div>${U.btn('Notruf absetzen', {}, { type: 'submit', kind: 'pri danger block' })}</form>`),
      sendSos: async (c, d) => { if (await T.run('dispatch:call', { job: d.job, text: d.text, anonymous: !!d.anonymous, place: place() }, 'Notruf ist raus')) c.closeSheet(); },
    },
  });
})();
