/* Bank: Überweisen an eine Kontonummer oder an Personen in der Nähe */
(() => {
  const U = T.ui, D = T.data;
  T.app({
    id: 'bank', name: 'Bank', icon: 'bank', tint: 'linear-gradient(#c23b3b,#7d1f2a)', state: () => ({ to: '' }), param: (c, p) => c.set(p),
    view: c => {
      const a = D.profile.accounts, b = D.bank, tx = D.finance.tx;
      return U.page({ title: 'Bank', body: html`<div class="cols main-side"><div>
        <div class="bankcard"><span>Maze Bank</span><b>${T.money(a.bank)}</b><div><small>${D.profile.name}</small><small class="acc">${b.account.replace(/^(..)(....)(..)$/, '$1 $2 $3')}</small></div></div>
        <div class="card"><h3>Überweisen</h3><form data-submit="check"><div class="fields">${U.field('Kontonummer', 'account', { value: c.s.to, ph: 'LS 7F3A 21', max: 14 })}${U.person('Oder Person in der Nähe', 'target', { first: [['', 'Niemand']] })}${U.field('Betrag in $', 'amount', { type: 'number', req: true, extra: ` min="1" max="${b.max}" step="1"` })}${U.field('Verwendungszweck', 'why', { max: 80, ph: 'Optional' })}</div>${U.btn('Weiter', {}, { type: 'submit', kind: 'pri block' })}</form></div></div>
        <div>${b.recent.length > 0 && U.group('Zuletzt überwiesen an', b.recent.map(r => U.row({ lead: U.avatar(r.name), title: r.name, sub: r.account, chev: true, data: { act: 'use', acc: r.account } })))}${U.group('Umsätze', tx.length ? tx.slice(0, 12).map(T.txRow) : html`<div class="row"><span class="t muted">Noch keine Umsätze</span></div>`)}${U.group(null, U.row({ icon: 'chart-pie-slice', tint: '#4a57b0', title: 'Auswertung in Finanzen', chev: true, data: { act: '$open', app: 'finance' } }))}</div></div>` });
    },
    actions: {
      use: (c, d) => { c.s.to = d.acc; c.render(); const i = T.$('input[name=account]', c.el); if (i) { i.value = d.acc; i._dirty = true; } T.$('input[name=amount]', c.el)?.focus(); },
      check: async (c, d) => {
        const n = Math.floor(+d.amount), acc = d.account.trim(); if (!acc && !d.target) return T.toast('Trag eine Kontonummer ein oder wähle eine Person.', 'bad');
        if (!(n > 0) || n > D.profile.accounts.bank) return T.toast(`Möglich sind höchstens ${T.money(D.profile.accounts.bank)}.`, 'bad');
        let name; if (acc) { const r = await T.run('bank:lookup', { account: acc }); if (!r) return; name = r.name; } else name = D.nearby.find(x => String(x.id) === d.target)?.name;
        c.order = { amount: n, why: d.why, ...(acc ? { account: acc } : { target: +d.target }) };
        c.sheet('Überweisung prüfen', () => html`${U.group(null, html`${U.row({ title: 'An', val: name, strong: true })}${acc && U.row({ title: 'Konto', val: acc.toUpperCase() })}${U.row({ title: 'Betrag', val: T.money(n), strong: true })}${d.why && U.row({ title: 'Zweck', val: d.why })}`)}${U.btn(`${T.money(n)} überweisen`, { act: 'send' }, { kind: 'pri block' })}`);
      },
      send: async c => { const o = c.order; if (!o) return; c.order = null; const r = await T.run('bank:transfer', o); if (!r) { c.closeSheet(); return; } D.profile.accounts.bank = r.bank; T.toast(`${T.money(o.amount)} an ${r.name} überwiesen`); T.sound.ok(); T.$$('form input', c.el).forEach(i => { i.value = ''; i._dirty = false; }); c.s.to = ''; c.closeSheet(); T.emit('data'); },
    },
  });
})();
