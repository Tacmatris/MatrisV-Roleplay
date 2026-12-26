(() => {
  const U = T.ui, D = T.data, STEP = ['Bestellt', 'Verpackt', 'Unterwegs', 'Geliefert'];
  T.app({
    id: 'logistics', name: 'Lager', icon: 'package', tint: 'linear-gradient(#b5793c,#7a4a19)', state: () => ({ tab: 'stock', q: '' }),
    view: c => {
      const L = D.logistics, low = L.stock.filter(s => s.qty < s.min), q = c.s.q.toLowerCase();
      return U.page({ title: 'Lager', sub: html`${U.seg('tab', [['stock', 'Bestand'], ['orders', `Bestellungen (${L.orders.filter(o => o.state < 3).length})`]], c.s.tab)}${c.s.tab === 'stock' && U.search('q', c.s.q, 'Artikel suchen')}`, scroll: c.s.tab,
        body: c.s.tab === 'stock' ? html`${low.length > 0 && html`<div class="warnbox l1">${T.icon('warning')}<div><b>${low.length} Artikel unter Mindestbestand</b><p>${low.map(s => s.name).join(', ')}</p></div>${U.btn('Alle auffüllen', { act: 'refill' }, { kind: 'pri' })}</div>`}${U.table([['Artikel'], ['Bestand'], ['Menge', 1], ['Stückpreis', 1], ['', 1]], L.stock.filter(s => !q || s.name.toLowerCase().includes(q)).map(s => [s.name, html`<div style="min-width:9rem">${U.meter(s.qty / s.max * 100, s.qty < s.min ? 'bad' : 'good')}</div>`, `${s.qty} von ${s.max}`, T.money(s.price), U.btn('Bestellen', { act: 'order', id: s.id }, { dis: s.qty >= s.max })]))}`
          : L.orders.map(o => html`<div class="card order"><h3>${o.qty} × ${o.item}<span class="muted small">${o.id}</span></h3><ol class="steps">${STEP.map((s, i) => html`<li class="${i <= o.state ? 'on' : ''}">${s}</li>`)}</ol><p class="muted">${o.state === 3 ? `Geliefert von ${o.driver}` : o.driver ? `${o.driver} ist in etwa ${o.eta} Minuten da` : 'Wartet auf einen Fahrer'}</p></div>`) });
    },
    actions: {
      order: (c, d) => { const s = D.logistics.stock.find(x => x.id === d.id), max = s.max - s.qty; c.sheet(`${s.name} bestellen`, () => html`<form data-submit="send" data-id="${s.id}">${U.field(`Menge, höchstens ${max}`, 'qty', { type: 'number', value: Math.min(max, 20), req: true, extra: ` min="1" max="${max}"` })}<p class="muted" style="margin-bottom:1rem">${T.money(s.price)} pro Stück, bezahlt aus der Firmenkasse.</p>${U.btn('Bestellen', {}, { type: 'submit', kind: 'pri block' })}</form>`); },
      send: async (c, d) => { const s = D.logistics.stock.find(x => x.id === d.id), n = Math.floor(+d.qty); if (!(n > 0) || n > s.max - s.qty) return T.toast('Diese Menge passt nicht ins Lager.', 'bad'); if (await T.run('logistics:order', { item: s.id, qty: n }, `${n} × ${s.name} bestellt`)) { D.logistics.orders.unshift({ id: 'B-' + (1043 + D.logistics.orders.length), item: s.name, qty: n, state: 0 }); c.closeSheet(); c.render(); } },
      refill: async c => { for (const s of D.logistics.stock.filter(x => x.qty < x.min)) await c.def.actions.send(c, { id: s.id, qty: s.max - s.qty }); c.set({ tab: 'orders' }); },
    },
  });
})();
